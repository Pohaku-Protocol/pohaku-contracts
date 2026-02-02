// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./PortfolioBase.t.sol";

// Domain: End-to-end integration tests for complete auction lifecycles
contract PortfolioIntegrationTest is PortfolioBase {
    // Additional market makers for integration tests
    address public mm2 = address(0x3);
    address public mm3 = address(0x4);

    function test_FullAuctionLifecycle_SuccessfulRebalance() public {
        // Setup: Deploy portfolio with initial tokens
        address[] memory initialTokens = new address[](2);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);

        uint256[] memory initialWeights = new uint256[](2);
        initialWeights[0] = 100;
        initialWeights[1] = 200;

        portfolio = new Portfolio(
            "Portfolio LP Token",
            "PLP",
            initialTokens,
            initialWeights,
            address(stakingToken),
            SUBMIT_BID_DURATION,
            REVEAL_BID_DURATION,
            REBALANCING_DURATION,
            TOLERANCE,
            MINIMUM_STAKE
        );

        // Setup: Initial LP deposit to bootstrap portfolio
        uint256 depositAmount = 1000 * 10**18;
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        portfolio.deposit(depositAmount);
        vm.stopPrank();

        uint256 initialTotalSupply = portfolio.totalSupply();
        assertEq(initialTotalSupply, depositAmount);

        // Setup: Manager proposes rebalance to 3 tokens with different weights
        address[] memory futureTokens = new address[](3);
        futureTokens[0] = address(token0);
        futureTokens[1] = address(token1);
        futureTokens[2] = address(token2);

        uint256[] memory futureWeights = new uint256[](3);
        futureWeights[0] = 100;
        futureWeights[1] = 300;
        futureWeights[2] = 400;

        portfolio.proposeRebalance(futureTokens, futureWeights);
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.SUBMIT_BIDS));

        // Setup: 3 market makers stake tokens
        uint256 stakeAmount = MINIMUM_STAKE;
        stakingToken.transfer(mm1, stakeAmount);
        stakingToken.transfer(mm2, stakeAmount);
        stakingToken.transfer(mm3, stakeAmount);

        vm.prank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm1);
        portfolio.stake(stakeAmount);

        vm.prank(mm2);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm2);
        portfolio.stake(stakeAmount);

        vm.prank(mm3);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm3);
        portfolio.stake(stakeAmount);

        // Action: 3 MMs submit sealed bids (mm1: high bid, mm2: low bid, mm3: medium bid)
        uint256 bidAmount1 = 5e17; // 50% = 0.5 LP tokens per existing LP token
        uint256 bidAmount2 = 3e17; // 30% = 0.3 LP tokens per existing LP token (lowest, should win)
        uint256 bidAmount3 = 4e17; // 40% = 0.4 LP tokens per existing LP token

        bytes32 salt1 = keccak256("salt1");
        bytes32 salt2 = keccak256("salt2");
        bytes32 salt3 = keccak256("salt3");

        bytes32 bidHash1 = keccak256(abi.encodePacked(bidAmount1, salt1));
        bytes32 bidHash2 = keccak256(abi.encodePacked(bidAmount2, salt2));
        bytes32 bidHash3 = keccak256(abi.encodePacked(bidAmount3, salt3));

        vm.prank(mm1);
        portfolio.submitBid(bidHash1);

        vm.prank(mm2);
        portfolio.submitBid(bidHash2);

        vm.prank(mm3);
        portfolio.submitBid(bidHash3);

        // Action: Advance to REVEAL_BIDS phase
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REVEAL_BIDS));

        // Action: All 3 MMs reveal their bids
        vm.prank(mm1);
        portfolio.revealBid(bidAmount1, salt1);

        vm.prank(mm2);
        portfolio.revealBid(bidAmount2, salt2);

        vm.prank(mm3);
        portfolio.revealBid(bidAmount3, salt3);

        // Action: Advance to REBALANCING phase
        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REBALANCING));
        assertEq(portfolio.currentWinner(), mm2); // Lowest bidder wins

        // Action: Winner (mm2) adds tokens to rebalance portfolio
        // Calculate required amounts based on futureWeights
        // We need to add token2 (newly added) and add more token1
        // Current balances: token0 = 1000e18, token1 = 2000e18
        // Future ratios: 100:300:400
        // Reference token (token0) balance = 1000e18
        // Required: token1 = (1000e18 * 300) / 100 = 3000e18, token2 = (1000e18 * 400) / 100 = 4000e18

        uint256 token0Balance = token0.balanceOf(address(portfolio));
        uint256 requiredToken1 = (token0Balance * futureWeights[1]) / futureWeights[0];
        uint256 requiredToken2 = (token0Balance * futureWeights[2]) / futureWeights[0];

        uint256 currentToken1 = token1.balanceOf(address(portfolio));
        uint256 token1ToAdd = requiredToken1 - currentToken1;
        uint256 token2ToAdd = requiredToken2; // Token2 not in current portfolio, add full amount

        // Transfer tokens to winner for rebalancing
        token1.transfer(mm2, token1ToAdd);
        token2.transfer(mm2, token2ToAdd);

        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 0; // token0 already in portfolio, don't add
        amounts[1] = token1ToAdd;
        amounts[2] = token2ToAdd;

        vm.startPrank(mm2);
        token1.approve(address(portfolio), token1ToAdd);
        token2.approve(address(portfolio), token2ToAdd);

        uint256 mm2BalanceBefore = portfolio.balanceOf(mm2);
        portfolio.addTokens(futureTokens, amounts);
        vm.stopPrank();

        // Assertions: Verify final state
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.IDLE));

        // Verify portfolio tokens/weights updated to future state
        address[] memory finalTokens = portfolio.getTokens();
        assertEq(finalTokens.length, 3);
        assertEq(finalTokens[0], address(token0));
        assertEq(finalTokens[1], address(token1));
        assertEq(finalTokens[2], address(token2));

        uint256[] memory finalWeights = portfolio.getWeights();
        assertEq(finalWeights[0], 100);
        assertEq(finalWeights[1], 300);
        assertEq(finalWeights[2], 400);

        // Verify winner received LP tokens as reward
        uint256 expectedReward = (bidAmount2 * initialTotalSupply) / 1e18;
        uint256 mm2BalanceAfter = portfolio.balanceOf(mm2);
        assertEq(mm2BalanceAfter - mm2BalanceBefore, expectedReward);

        // Verify auction state cleaned up
        assertEq(portfolio.currentWinner(), address(0));
        assertEq(portfolio.winningBid(), 0);
    }

    function test_IncorrectAmountsThenRetry_EventuallySucceeds() public {
        // Setup: Same as test_FullAuctionLifecycle through winner determination
        address[] memory initialTokens = new address[](2);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);

        uint256[] memory initialWeights = new uint256[](2);
        initialWeights[0] = 100;
        initialWeights[1] = 200;

        portfolio = new Portfolio(
            "Portfolio LP Token",
            "PLP",
            initialTokens,
            initialWeights,
            address(stakingToken),
            SUBMIT_BID_DURATION,
            REVEAL_BID_DURATION,
            REBALANCING_DURATION,
            TOLERANCE,
            MINIMUM_STAKE
        );

        uint256 depositAmount = 1000 * 10**18;
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        portfolio.deposit(depositAmount);
        vm.stopPrank();

        uint256 initialTotalSupply = portfolio.totalSupply();

        address[] memory futureTokens = new address[](3);
        futureTokens[0] = address(token0);
        futureTokens[1] = address(token1);
        futureTokens[2] = address(token2);

        uint256[] memory futureWeights = new uint256[](3);
        futureWeights[0] = 100;
        futureWeights[1] = 300;
        futureWeights[2] = 400;

        portfolio.proposeRebalance(futureTokens, futureWeights);

        uint256 stakeAmount = MINIMUM_STAKE;
        stakingToken.transfer(mm1, stakeAmount);
        vm.prank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm1);
        portfolio.stake(stakeAmount);

        uint256 bidAmount = 3e17;
        bytes32 salt = keccak256("salt");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        assertEq(portfolio.currentWinner(), mm1);

        // Action 1: Winner tries with INCORRECT amounts (wrong ratios)
        uint256 token0Balance = token0.balanceOf(address(portfolio));
        uint256 requiredToken1 = (token0Balance * futureWeights[1]) / futureWeights[0];
        uint256 requiredToken2 = (token0Balance * futureWeights[2]) / futureWeights[0];
        uint256 currentToken1 = token1.balanceOf(address(portfolio));
        uint256 token1ToAdd = requiredToken1 - currentToken1;
        uint256 token2ToAdd = requiredToken2;

        // Provide 10% LESS than required for token1 (creates wrong ratio)
        uint256 incorrectToken1ToAdd = (token1ToAdd * 90) / 100;

        // Transfer tokens for BOTH failed attempt and successful retry
        // (failed attempt consumes tokens even though it reverts)
        token1.transfer(mm1, incorrectToken1ToAdd + token1ToAdd);
        token2.transfer(mm1, token2ToAdd * 2); // Need tokens for both attempts

        uint256[] memory incorrectAmounts = new uint256[](3);
        incorrectAmounts[0] = 0;
        incorrectAmounts[1] = incorrectToken1ToAdd;
        incorrectAmounts[2] = token2ToAdd;

        vm.startPrank(mm1);
        token1.approve(address(portfolio), incorrectToken1ToAdd + token1ToAdd);
        token2.approve(address(portfolio), token2ToAdd * 2);

        // Expect revert due to ratio verification failure
        vm.expectRevert("Ratio verification failed");
        portfolio.addTokens(futureTokens, incorrectAmounts);

        // Verify still in REBALANCING state (revert didn't break state)
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REBALANCING));
        assertEq(portfolio.currentWinner(), mm1);

        // Action 2: Winner retries with CORRECT amounts
        uint256[] memory correctAmounts = new uint256[](3);
        correctAmounts[0] = 0;
        correctAmounts[1] = token1ToAdd;
        correctAmounts[2] = token2ToAdd;

        uint256 mm1BalanceBefore = portfolio.balanceOf(mm1);
        portfolio.addTokens(futureTokens, correctAmounts);
        vm.stopPrank();

        // Assertions: Verify success
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.IDLE));

        uint256 expectedReward = (bidAmount * initialTotalSupply) / 1e18;
        uint256 mm1BalanceAfter = portfolio.balanceOf(mm1);
        assertEq(mm1BalanceAfter - mm1BalanceBefore, expectedReward);

        address[] memory finalTokens = portfolio.getTokens();
        assertEq(finalTokens.length, 3);

        uint256[] memory finalWeights = portfolio.getWeights();
        assertEq(finalWeights[0], 100);
        assertEq(finalWeights[1], 300);
        assertEq(finalWeights[2], 400);
    }

    function test_WinnerTimeout_SlashesWinnerPreservesState() public {
        // Setup: Deploy portfolio with initial tokens
        address[] memory initialTokens = new address[](2);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);

        uint256[] memory initialWeights = new uint256[](2);
        initialWeights[0] = 100;
        initialWeights[1] = 200;

        portfolio = new Portfolio(
            "Portfolio LP Token",
            "PLP",
            initialTokens,
            initialWeights,
            address(stakingToken),
            SUBMIT_BID_DURATION,
            REVEAL_BID_DURATION,
            REBALANCING_DURATION,
            TOLERANCE,
            MINIMUM_STAKE
        );

        // Setup: Initial LP deposit
        uint256 depositAmount = 1000 * 10**18;
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        portfolio.deposit(depositAmount);
        vm.stopPrank();

        // Setup: Manager proposes rebalance (2 tokens → 3 tokens)
        address[] memory futureTokens = new address[](3);
        futureTokens[0] = address(token0);
        futureTokens[1] = address(token1);
        futureTokens[2] = address(token2);

        uint256[] memory futureWeights = new uint256[](3);
        futureWeights[0] = 100;
        futureWeights[1] = 300;
        futureWeights[2] = 400;

        portfolio.proposeRebalance(futureTokens, futureWeights);

        // Setup: MM stakes and submits bid
        uint256 stakeAmount = MINIMUM_STAKE;
        stakingToken.transfer(mm1, stakeAmount);
        vm.prank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm1);
        portfolio.stake(stakeAmount);

        uint256 bidAmount = 3e17;
        bytes32 salt = keccak256("salt");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Setup: Advance to REVEAL_BIDS and reveal
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        // Setup: Advance to REBALANCING phase
        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REBALANCING));
        assertEq(portfolio.currentWinner(), mm1);

        // Record current state before timeout
        address[] memory tokensBeforeTimeout = portfolio.getTokens();
        uint256[] memory weightsBeforeTimeout = portfolio.getWeights();
        uint256 mm1StakeBefore = portfolio.stakes(mm1);
        assertEq(mm1StakeBefore, stakeAmount); // Winner should have stake

        // Action: Time advances past rebalancingDuration WITHOUT winner calling addTokens()
        vm.warp(block.timestamp + REBALANCING_DURATION);

        // Action: Anyone (not the winner) calls timeoutRebalancing()
        address randomCaller = address(0x999);
        vm.prank(randomCaller);
        portfolio.timeoutRebalancing();

        // Assertions: Winner's stake slashed (burned to 0)
        uint256 mm1StakeAfter = portfolio.stakes(mm1);
        assertEq(mm1StakeAfter, 0, "Winner's stake should be slashed to 0");

        // Assertions: Current portfolio state UNCHANGED (preserves pre-rebalance state)
        address[] memory tokensAfterTimeout = portfolio.getTokens();
        uint256[] memory weightsAfterTimeout = portfolio.getWeights();

        assertEq(tokensAfterTimeout.length, tokensBeforeTimeout.length, "Token count should remain unchanged");
        assertEq(tokensAfterTimeout.length, 2, "Should still have 2 tokens (not 3)");
        assertEq(tokensAfterTimeout[0], tokensBeforeTimeout[0], "Token 0 should remain unchanged");
        assertEq(tokensAfterTimeout[1], tokensBeforeTimeout[1], "Token 1 should remain unchanged");

        assertEq(weightsAfterTimeout.length, weightsBeforeTimeout.length, "Weight count should remain unchanged");
        assertEq(weightsAfterTimeout[0], weightsBeforeTimeout[0], "Weight 0 should remain unchanged");
        assertEq(weightsAfterTimeout[1], weightsBeforeTimeout[1], "Weight 1 should remain unchanged");

        // Assertions: Auction state cleaned up and transitions to IDLE
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.IDLE), "Should transition to IDLE");
        assertEq(portfolio.currentWinner(), address(0), "currentWinner should be cleared");
        assertEq(portfolio.winningBid(), 0, "winningBid should be cleared");

        // Assertions: Winner can now unstake (hasActiveBid cleared after timeout cleanup)
        // Note: Winner's stake is 0 after slashing, but hasActiveBid should be false
        // We can verify this by checking a non-winner MM can unstake if they had staked
        stakingToken.transfer(mm2, stakeAmount);
        vm.prank(mm2);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm2);
        portfolio.stake(stakeAmount);

        // mm2 wasn't involved in this auction, so should be able to unstake immediately
        vm.prank(mm2);
        portfolio.unstake(stakeAmount);
        assertEq(portfolio.stakes(mm2), 0, "Non-participant should be able to unstake");
    }

    function test_MixedReveals_SlashesNonRevealersWinnerSucceeds() public {
        // Setup: Deploy portfolio with initial tokens
        address[] memory initialTokens = new address[](2);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);

        uint256[] memory initialWeights = new uint256[](2);
        initialWeights[0] = 100;
        initialWeights[1] = 200;

        portfolio = new Portfolio(
            "Portfolio LP Token",
            "PLP",
            initialTokens,
            initialWeights,
            address(stakingToken),
            SUBMIT_BID_DURATION,
            REVEAL_BID_DURATION,
            REBALANCING_DURATION,
            TOLERANCE,
            MINIMUM_STAKE
        );

        // Setup: Initial LP deposit
        uint256 depositAmount = 1000 * 10**18;
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        portfolio.deposit(depositAmount);
        vm.stopPrank();

        uint256 initialTotalSupply = portfolio.totalSupply();

        // Setup: Manager proposes rebalance (2 tokens → 3 tokens)
        address[] memory futureTokens = new address[](3);
        futureTokens[0] = address(token0);
        futureTokens[1] = address(token1);
        futureTokens[2] = address(token2);

        uint256[] memory futureWeights = new uint256[](3);
        futureWeights[0] = 100;
        futureWeights[1] = 300;
        futureWeights[2] = 400;

        portfolio.proposeRebalance(futureTokens, futureWeights);

        // Setup: 3 MMs stake tokens
        uint256 stakeAmount = MINIMUM_STAKE;
        stakingToken.transfer(mm1, stakeAmount);
        stakingToken.transfer(mm2, stakeAmount);
        stakingToken.transfer(mm3, stakeAmount);

        vm.prank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm1);
        portfolio.stake(stakeAmount);

        vm.prank(mm2);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm2);
        portfolio.stake(stakeAmount);

        vm.prank(mm3);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm3);
        portfolio.stake(stakeAmount);

        // Record initial stakes
        uint256 mm1StakeBefore = portfolio.stakes(mm1);
        uint256 mm2StakeBefore = portfolio.stakes(mm2);
        uint256 mm3StakeBefore = portfolio.stakes(mm3);

        assertEq(mm1StakeBefore, stakeAmount);
        assertEq(mm2StakeBefore, stakeAmount);
        assertEq(mm3StakeBefore, stakeAmount);

        // Action: 3 MMs submit sealed bids
        uint256 bidAmount1 = 5e17; // mm1: 50% (high bid)
        uint256 bidAmount2 = 3e17; // mm2: 30% (low bid, should win)
        uint256 bidAmount3 = 4e17; // mm3: 40% (medium bid, but won't reveal)

        bytes32 salt1 = keccak256("salt1");
        bytes32 salt2 = keccak256("salt2");
        bytes32 salt3 = keccak256("salt3");

        bytes32 bidHash1 = keccak256(abi.encodePacked(bidAmount1, salt1));
        bytes32 bidHash2 = keccak256(abi.encodePacked(bidAmount2, salt2));
        bytes32 bidHash3 = keccak256(abi.encodePacked(bidAmount3, salt3));

        vm.prank(mm1);
        portfolio.submitBid(bidHash1);

        vm.prank(mm2);
        portfolio.submitBid(bidHash2);

        vm.prank(mm3);
        portfolio.submitBid(bidHash3);

        // Action: Advance to REVEAL_BIDS phase
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REVEAL_BIDS));

        // Action: Only 2 MMs reveal (mm1 and mm2), mm3 FAILS to reveal
        vm.prank(mm1);
        portfolio.revealBid(bidAmount1, salt1);

        vm.prank(mm2);
        portfolio.revealBid(bidAmount2, salt2);

        // mm3 does NOT reveal (griefing behavior)

        // Action: Advance to REBALANCING phase - this should slash mm3
        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Assertions: Non-revealer (mm3) stake slashed to 0
        uint256 mm3StakeAfter = portfolio.stakes(mm3);
        assertEq(mm3StakeAfter, 0, "Non-revealer's stake should be slashed to 0");

        // Assertions: Revealers (mm1, mm2) stakes unchanged
        uint256 mm1StakeAfter = portfolio.stakes(mm1);
        uint256 mm2StakeAfter = portfolio.stakes(mm2);
        assertEq(mm1StakeAfter, stakeAmount, "Revealer mm1 stake should be unchanged");
        assertEq(mm2StakeAfter, stakeAmount, "Revealer mm2 stake should be unchanged");

        // Assertions: Lower of 2 revealers (mm2 with 3e17) wins
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REBALANCING));
        assertEq(portfolio.currentWinner(), mm2, "mm2 should win (lowest revealed bid)");
        assertEq(portfolio.winningBid(), bidAmount2, "Winning bid should be mm2's bid");

        // Action: Winner (mm2) successfully rebalances portfolio
        uint256 token0Balance = token0.balanceOf(address(portfolio));
        uint256 requiredToken1 = (token0Balance * futureWeights[1]) / futureWeights[0];
        uint256 requiredToken2 = (token0Balance * futureWeights[2]) / futureWeights[0];

        uint256 currentToken1 = token1.balanceOf(address(portfolio));
        uint256 token1ToAdd = requiredToken1 - currentToken1;
        uint256 token2ToAdd = requiredToken2;

        token1.transfer(mm2, token1ToAdd);
        token2.transfer(mm2, token2ToAdd);

        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 0;
        amounts[1] = token1ToAdd;
        amounts[2] = token2ToAdd;

        vm.startPrank(mm2);
        token1.approve(address(portfolio), token1ToAdd);
        token2.approve(address(portfolio), token2ToAdd);

        uint256 mm2BalanceBefore = portfolio.balanceOf(mm2);
        portfolio.addTokens(futureTokens, amounts);
        vm.stopPrank();

        // Assertions: Winner receives LP token reward
        uint256 expectedReward = (bidAmount2 * initialTotalSupply) / 1e18;
        uint256 mm2BalanceAfter = portfolio.balanceOf(mm2);
        assertEq(mm2BalanceAfter - mm2BalanceBefore, expectedReward, "Winner should receive LP reward");

        // Assertions: Portfolio successfully rebalanced
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.IDLE), "Should transition to IDLE");

        address[] memory finalTokens = portfolio.getTokens();
        assertEq(finalTokens.length, 3, "Should have 3 tokens after rebalancing");
        assertEq(finalTokens[0], address(token0));
        assertEq(finalTokens[1], address(token1));
        assertEq(finalTokens[2], address(token2));

        uint256[] memory finalWeights = portfolio.getWeights();
        assertEq(finalWeights[0], 100);
        assertEq(finalWeights[1], 300);
        assertEq(finalWeights[2], 400);

        // Assertions: Auction state cleaned up
        assertEq(portfolio.currentWinner(), address(0), "currentWinner should be cleared");
        assertEq(portfolio.winningBid(), 0, "winningBid should be cleared");
    }

    function test_TwoSequentialAuctions_BothSucceed() public {
        // Setup: Deploy portfolio with initial 2 tokens
        address[] memory initialTokens = new address[](2);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);

        uint256[] memory initialWeights = new uint256[](2);
        initialWeights[0] = 100;
        initialWeights[1] = 200;

        portfolio = new Portfolio(
            "Portfolio LP Token",
            "PLP",
            initialTokens,
            initialWeights,
            address(stakingToken),
            SUBMIT_BID_DURATION,
            REVEAL_BID_DURATION,
            REBALANCING_DURATION,
            TOLERANCE,
            MINIMUM_STAKE
        );

        // Setup: Initial LP deposit to bootstrap portfolio
        uint256 depositAmount = 1000 * 10**18;
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        portfolio.deposit(depositAmount);
        vm.stopPrank();

        uint256 initialTotalSupply = portfolio.totalSupply();
        assertEq(initialTotalSupply, depositAmount);

        // ===== FIRST AUCTION =====
        // Setup: Manager proposes first rebalance (2 tokens → 3 tokens)
        address[] memory firstFutureTokens = new address[](3);
        firstFutureTokens[0] = address(token0);
        firstFutureTokens[1] = address(token1);
        firstFutureTokens[2] = address(token2);

        uint256[] memory firstFutureWeights = new uint256[](3);
        firstFutureWeights[0] = 100;
        firstFutureWeights[1] = 300;
        firstFutureWeights[2] = 400;

        portfolio.proposeRebalance(firstFutureTokens, firstFutureWeights);
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.SUBMIT_BIDS));

        // Setup: 3 market makers stake tokens for first auction
        uint256 stakeAmount = MINIMUM_STAKE;
        stakingToken.transfer(mm1, stakeAmount);
        stakingToken.transfer(mm2, stakeAmount);
        stakingToken.transfer(mm3, stakeAmount);

        vm.prank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm1);
        portfolio.stake(stakeAmount);

        vm.prank(mm2);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm2);
        portfolio.stake(stakeAmount);

        vm.prank(mm3);
        stakingToken.approve(address(portfolio), stakeAmount);
        vm.prank(mm3);
        portfolio.stake(stakeAmount);

        // Action: 3 MMs submit sealed bids for first auction
        uint256 bidAmount1_auction1 = 5e17; // mm1: 50%
        uint256 bidAmount2_auction1 = 3e17; // mm2: 30% (lowest, should win)
        uint256 bidAmount3_auction1 = 4e17; // mm3: 40%

        bytes32 salt1_auction1 = keccak256("auction1_salt1");
        bytes32 salt2_auction1 = keccak256("auction1_salt2");
        bytes32 salt3_auction1 = keccak256("auction1_salt3");

        bytes32 bidHash1_auction1 = keccak256(abi.encodePacked(bidAmount1_auction1, salt1_auction1));
        bytes32 bidHash2_auction1 = keccak256(abi.encodePacked(bidAmount2_auction1, salt2_auction1));
        bytes32 bidHash3_auction1 = keccak256(abi.encodePacked(bidAmount3_auction1, salt3_auction1));

        vm.prank(mm1);
        portfolio.submitBid(bidHash1_auction1);

        vm.prank(mm2);
        portfolio.submitBid(bidHash2_auction1);

        vm.prank(mm3);
        portfolio.submitBid(bidHash3_auction1);

        // Action: Advance to REVEAL_BIDS phase for first auction
        uint256 currentTime = block.timestamp + SUBMIT_BID_DURATION;
        vm.warp(currentTime);
        portfolio.advanceFromSubmitBids();
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REVEAL_BIDS));

        // Action: All 3 MMs reveal their bids for first auction
        vm.prank(mm1);
        portfolio.revealBid(bidAmount1_auction1, salt1_auction1);

        vm.prank(mm2);
        portfolio.revealBid(bidAmount2_auction1, salt2_auction1);

        vm.prank(mm3);
        portfolio.revealBid(bidAmount3_auction1, salt3_auction1);

        // Action: Advance to REBALANCING phase for first auction
        currentTime = currentTime + REVEAL_BID_DURATION;
        vm.warp(currentTime);
        portfolio.advanceFromRevealBids();
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REBALANCING));
        assertEq(portfolio.currentWinner(), mm2); // mm2 has lowest bid

        // Action: Winner (mm2) adds tokens to rebalance portfolio for first auction
        uint256 token0Balance_auction1 = token0.balanceOf(address(portfolio));
        uint256 requiredToken1_auction1 = (token0Balance_auction1 * firstFutureWeights[1]) / firstFutureWeights[0];
        uint256 requiredToken2_auction1 = (token0Balance_auction1 * firstFutureWeights[2]) / firstFutureWeights[0];

        uint256 currentToken1_auction1 = token1.balanceOf(address(portfolio));
        uint256 token1ToAdd_auction1 = requiredToken1_auction1 - currentToken1_auction1;
        uint256 token2ToAdd_auction1 = requiredToken2_auction1; // Token2 not in current portfolio

        // Transfer tokens to winner for first auction rebalancing
        token1.transfer(mm2, token1ToAdd_auction1);
        token2.transfer(mm2, token2ToAdd_auction1);

        uint256[] memory amounts_auction1 = new uint256[](3);
        amounts_auction1[0] = 0; // token0 already in portfolio
        amounts_auction1[1] = token1ToAdd_auction1;
        amounts_auction1[2] = token2ToAdd_auction1;

        vm.startPrank(mm2);
        token1.approve(address(portfolio), token1ToAdd_auction1);
        token2.approve(address(portfolio), token2ToAdd_auction1);

        uint256 mm2BalanceBefore_auction1 = portfolio.balanceOf(mm2);
        portfolio.addTokens(firstFutureTokens, amounts_auction1);
        vm.stopPrank();

        // Assertions: Verify first auction completed successfully
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.IDLE), "Should be IDLE after first auction");

        // Verify portfolio tokens/weights updated to first rebalance state
        address[] memory tokensAfterAuction1 = portfolio.getTokens();
        assertEq(tokensAfterAuction1.length, 3, "Should have 3 tokens after first auction");
        assertEq(tokensAfterAuction1[0], address(token0));
        assertEq(tokensAfterAuction1[1], address(token1));
        assertEq(tokensAfterAuction1[2], address(token2));

        uint256[] memory weightsAfterAuction1 = portfolio.getWeights();
        assertEq(weightsAfterAuction1[0], 100);
        assertEq(weightsAfterAuction1[1], 300);
        assertEq(weightsAfterAuction1[2], 400);

        // Verify winner received LP tokens as reward for first auction
        uint256 expectedReward_auction1 = (bidAmount2_auction1 * initialTotalSupply) / 1e18;
        uint256 mm2BalanceAfter_auction1 = portfolio.balanceOf(mm2);
        assertEq(mm2BalanceAfter_auction1 - mm2BalanceBefore_auction1, expectedReward_auction1, "mm2 should receive first auction reward");

        // Verify auction state cleaned up
        assertEq(portfolio.currentWinner(), address(0), "currentWinner should be cleared after first auction");
        assertEq(portfolio.winningBid(), 0, "winningBid should be cleared after first auction");

        uint256 totalSupplyAfterAuction1 = portfolio.totalSupply();

        // ===== SECOND AUCTION =====
        // Setup: Manager proposes second rebalance (3 tokens → 3 tokens, different weights)
        address[] memory secondFutureTokens = new address[](3);
        secondFutureTokens[0] = address(token0);
        secondFutureTokens[1] = address(token1);
        secondFutureTokens[2] = address(token2);

        uint256[] memory secondFutureWeights = new uint256[](3);
        secondFutureWeights[0] = 100;
        secondFutureWeights[1] = 400;
        secondFutureWeights[2] = 500;

        portfolio.proposeRebalance(secondFutureTokens, secondFutureWeights);
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.SUBMIT_BIDS), "Should transition to SUBMIT_BIDS for second auction");

        // Action: 3 MMs submit sealed bids for second auction (can reuse same MMs)
        uint256 bidAmount1_auction2 = 4e17; // mm1: 40%
        uint256 bidAmount2_auction2 = 6e17; // mm2: 60%
        uint256 bidAmount3_auction2 = 2e17; // mm3: 20% (lowest, should win)

        bytes32 salt1_auction2 = keccak256("auction2_salt1");
        bytes32 salt2_auction2 = keccak256("auction2_salt2");
        bytes32 salt3_auction2 = keccak256("auction2_salt3");

        bytes32 bidHash1_auction2 = keccak256(abi.encodePacked(bidAmount1_auction2, salt1_auction2));
        bytes32 bidHash2_auction2 = keccak256(abi.encodePacked(bidAmount2_auction2, salt2_auction2));
        bytes32 bidHash3_auction2 = keccak256(abi.encodePacked(bidAmount3_auction2, salt3_auction2));

        vm.prank(mm1);
        portfolio.submitBid(bidHash1_auction2);

        vm.prank(mm2);
        portfolio.submitBid(bidHash2_auction2);

        vm.prank(mm3);
        portfolio.submitBid(bidHash3_auction2);

        // Action: Advance to REVEAL_BIDS phase for second auction
        currentTime = currentTime + SUBMIT_BID_DURATION;
        vm.warp(currentTime);
        portfolio.advanceFromSubmitBids();
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REVEAL_BIDS));

        // Action: All 3 MMs reveal their bids for second auction
        vm.prank(mm1);
        portfolio.revealBid(bidAmount1_auction2, salt1_auction2);

        vm.prank(mm2);
        portfolio.revealBid(bidAmount2_auction2, salt2_auction2);

        vm.prank(mm3);
        portfolio.revealBid(bidAmount3_auction2, salt3_auction2);

        // Action: Advance to REBALANCING phase for second auction
        currentTime = currentTime + REVEAL_BID_DURATION;
        vm.warp(currentTime);
        portfolio.advanceFromRevealBids();
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.REBALANCING));
        assertEq(portfolio.currentWinner(), mm3, "mm3 should win second auction (lowest bid)");

        // Action: Winner (mm3) adds tokens to rebalance portfolio for second auction
        // Note: Current balances are from FIRST auction result
        uint256 token0Balance_auction2 = token0.balanceOf(address(portfolio));
        uint256 requiredToken1_auction2 = (token0Balance_auction2 * secondFutureWeights[1]) / secondFutureWeights[0];
        uint256 requiredToken2_auction2 = (token0Balance_auction2 * secondFutureWeights[2]) / secondFutureWeights[0];

        uint256 currentToken1_auction2 = token1.balanceOf(address(portfolio));
        uint256 currentToken2_auction2 = token2.balanceOf(address(portfolio));

        // Calculate deltas - could be positive (add) or negative (would fail since MMs can't remove)
        uint256 token1ToAdd_auction2 = requiredToken1_auction2 > currentToken1_auction2 ? requiredToken1_auction2 - currentToken1_auction2 : 0;
        uint256 token2ToAdd_auction2 = requiredToken2_auction2 > currentToken2_auction2 ? requiredToken2_auction2 - currentToken2_auction2 : 0;

        // Transfer tokens to winner for second auction rebalancing
        if (token1ToAdd_auction2 > 0) {
            token1.transfer(mm3, token1ToAdd_auction2);
        }
        if (token2ToAdd_auction2 > 0) {
            token2.transfer(mm3, token2ToAdd_auction2);
        }

        uint256[] memory amounts_auction2 = new uint256[](3);
        amounts_auction2[0] = 0; // token0 already in portfolio
        amounts_auction2[1] = token1ToAdd_auction2;
        amounts_auction2[2] = token2ToAdd_auction2;

        vm.startPrank(mm3);
        if (token1ToAdd_auction2 > 0) {
            token1.approve(address(portfolio), token1ToAdd_auction2);
        }
        if (token2ToAdd_auction2 > 0) {
            token2.approve(address(portfolio), token2ToAdd_auction2);
        }

        uint256 mm3BalanceBefore_auction2 = portfolio.balanceOf(mm3);
        portfolio.addTokens(secondFutureTokens, amounts_auction2);
        vm.stopPrank();

        // Assertions: Verify second auction completed successfully
        assertEq(uint(portfolio.auctionState()), uint(Portfolio.AuctionState.IDLE), "Should be IDLE after second auction");

        // Verify portfolio tokens/weights updated to SECOND rebalance state (not first!)
        address[] memory finalTokens = portfolio.getTokens();
        assertEq(finalTokens.length, 3, "Should have 3 tokens after second auction");
        assertEq(finalTokens[0], address(token0));
        assertEq(finalTokens[1], address(token1));
        assertEq(finalTokens[2], address(token2));

        uint256[] memory finalWeights = portfolio.getWeights();
        assertEq(finalWeights[0], 100, "Final weight 0 should match second auction");
        assertEq(finalWeights[1], 400, "Final weight 1 should match second auction");
        assertEq(finalWeights[2], 500, "Final weight 2 should match second auction");

        // Verify winner received LP tokens as reward for second auction
        uint256 expectedReward_auction2 = (bidAmount3_auction2 * totalSupplyAfterAuction1) / 1e18;
        uint256 mm3BalanceAfter_auction2 = portfolio.balanceOf(mm3);
        assertEq(mm3BalanceAfter_auction2 - mm3BalanceBefore_auction2, expectedReward_auction2, "mm3 should receive second auction reward");

        // Verify auction state cleaned up after second auction
        assertEq(portfolio.currentWinner(), address(0), "currentWinner should be cleared after second auction");
        assertEq(portfolio.winningBid(), 0, "winningBid should be cleared after second auction");

        // Verify both winners have non-zero LP balances
        assertGt(portfolio.balanceOf(mm2), 0, "First auction winner (mm2) should have LP tokens");
        assertGt(portfolio.balanceOf(mm3), 0, "Second auction winner (mm3) should have LP tokens");
    }
}
