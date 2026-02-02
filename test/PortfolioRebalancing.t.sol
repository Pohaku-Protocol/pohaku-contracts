// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./PortfolioBase.t.sol";

// Domain: Rebalancing execution and timeout
contract PortfolioRebalancingTest is PortfolioBase {
    
    // Phase 12: Rebalancing - Add Tokens with Verification

    function test_AddTokensSuccessfulRebalance() public {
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

        // Setup: Initial LP deposit to create portfolio balance
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2); // weights[1] = 2 * weights[0]

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // Verify initial LP balance
        uint256 lpInitialBalance = portfolio.balanceOf(lp1);
        assertEq(lpInitialBalance, lpDepositAmount);

        // Setup: MM stakes
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Manager proposes rebalance (adding token2 to the portfolio)
        address[] memory newTokens = new address[](3);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);
        newTokens[2] = address(token2);

        uint256[] memory newWeights = new uint256[](3);
        newWeights[0] = 100;
        newWeights[1] = 200;
        newWeights[2] = 150;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM submits and reveals bid
        uint256 bidAmount = 5e17; // 0.5 = 50% of LP supply
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Advance to REVEAL_BIDS
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        // Advance to REBALANCING
        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Verify we're in REBALANCING state
        assertEq(uint256(portfolio.auctionState()), 3); // 3 = REBALANCING

        // Calculate correct amounts for rebalancing
        // Current balances: token0 = 1000, token1 = 2000, token2 = 0
        // Target ratios: 100:200:150
        // We need to add token2 such that: balance0/weight0 = balance1/weight1 = balance2/weight2
        // balance0/100 = balance1/200 = balance2/150
        // 1000/100 = 10, so balance2 should be 150 * 10 = 1500
        uint256 token2Amount = 1500 * 10**18;

        // Prepare tokens for MM to add
        token2.transfer(mm1, token2Amount);

        vm.startPrank(mm1);
        token2.approve(address(portfolio), token2Amount);

        // Build arrays for addTokens call
        address[] memory tokensAdded = new address[](3);
        tokensAdded[0] = address(token0);
        tokensAdded[1] = address(token1);
        tokensAdded[2] = address(token2);

        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 0; // Not adding more token0
        amounts[1] = 0; // Not adding more token1
        amounts[2] = token2Amount;

        // Record state before addTokens
        uint256 portfolioLPSupply = portfolio.totalSupply();
        uint256 mm1BalanceBefore = portfolio.balanceOf(mm1);

        // Call addTokens
        portfolio.addTokens(tokensAdded, amounts);
        vm.stopPrank();

        // Verify LP tokens minted to winner
        uint256 expectedLPReward = (bidAmount * portfolioLPSupply) / portfolio.BID_DENOMINATOR();
        uint256 mm1BalanceAfter = portfolio.balanceOf(mm1);
        assertEq(mm1BalanceAfter - mm1BalanceBefore, expectedLPReward);

        // Verify current state updated to match future state
        address[] memory currentTokens = portfolio.getTokens();
        assertEq(currentTokens.length, 3);
        assertEq(currentTokens[0], address(token0));
        assertEq(currentTokens[1], address(token1));
        assertEq(currentTokens[2], address(token2));

        uint256[] memory currentWeights = portfolio.getWeights();
        assertEq(currentWeights.length, 3);
        assertEq(currentWeights[0], 100);
        assertEq(currentWeights[1], 200);
        assertEq(currentWeights[2], 150);

        // Verify state transitioned to IDLE
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE

        // Verify auction data cleaned up
        assertEq(portfolio.currentWinner(), address(0));
        assertEq(portfolio.winningBid(), 0);
        address[] memory bidders = portfolio.getCurrentAuctionBidders();
        assertEq(bidders.length, 0);
        address[] memory futureTokensAfter = portfolio.getFutureTokens();
        assertEq(futureTokensAfter.length, 0);
    }

    function test_AddTokensFailsWithIncorrectAmounts() public {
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
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // Setup: MM stakes
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Manager proposes rebalance
        address[] memory newTokens = new address[](3);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);
        newTokens[2] = address(token2);

        uint256[] memory newWeights = new uint256[](3);
        newWeights[0] = 100;
        newWeights[1] = 200;
        newWeights[2] = 150;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM submits and reveals bid
        uint256 bidAmount = 5e17;
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Verify we're in REBALANCING state
        assertEq(uint256(portfolio.auctionState()), 3); // 3 = REBALANCING

        // Use INCORRECT amount for token2 (should be 1500, but we'll use 1000)
        uint256 incorrectToken2Amount = 1000 * 10**18;

        token2.transfer(mm1, incorrectToken2Amount);

        vm.startPrank(mm1);
        token2.approve(address(portfolio), incorrectToken2Amount);

        address[] memory tokensAdded = new address[](3);
        tokensAdded[0] = address(token0);
        tokensAdded[1] = address(token1);
        tokensAdded[2] = address(token2);

        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 0;
        amounts[1] = 0;
        amounts[2] = incorrectToken2Amount;

        // Record state before failed addTokens
        uint256 mm1BalanceBefore = portfolio.balanceOf(mm1);

        // Call addTokens with incorrect amounts - should revert
        vm.expectRevert("Ratio verification failed");
        portfolio.addTokens(tokensAdded, amounts);
        vm.stopPrank();

        // Verify state remains in REBALANCING
        assertEq(uint256(portfolio.auctionState()), 3); // 3 = REBALANCING

        // Verify no LP tokens minted
        assertEq(portfolio.balanceOf(mm1), mm1BalanceBefore);

        // Verify current state NOT updated
        address[] memory currentTokens = portfolio.getTokens();
        assertEq(currentTokens.length, 2); // Still has original 2 tokens
        assertEq(currentTokens[0], address(token0));
        assertEq(currentTokens[1], address(token1));
    }

    // ============ Phase 13: Rebalancing Timeout Tests ============

    function test_TimeoutRebalancing_AnyoneCanCallAfterDuration() public {
        // Setup portfolio and get to REBALANCING state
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

        // Initial LP deposit
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // MM stakes and participates in auction
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Propose rebalance
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM submits and reveals bid
        uint256 bidAmount = 5e17;
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Verify we're in REBALANCING state
        assertEq(uint256(portfolio.auctionState()), 3); // 3 = REBALANCING

        // Wait for rebalancing duration to elapse
        vm.warp(block.timestamp + REBALANCING_DURATION);

        // Random address (not manager, not MM) calls timeoutRebalancing
        address randomCaller = address(0x999);
        vm.prank(randomCaller);
        portfolio.timeoutRebalancing();

        // Verify state transitioned to IDLE
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE
    }

    function test_TimeoutRebalancing_SlashesWinner() public {
        // Setup portfolio and get to REBALANCING state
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

        // Initial LP deposit
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // MM stakes and participates in auction
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Propose rebalance
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM submits and reveals bid
        uint256 bidAmount = 5e17;
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Record winner's stake before timeout
        uint256 mm1StakeBefore = portfolio.stakes(mm1);
        assertEq(mm1StakeBefore, MINIMUM_STAKE);

        // Wait for rebalancing duration to elapse
        vm.warp(block.timestamp + REBALANCING_DURATION);

        // Call timeoutRebalancing
        portfolio.timeoutRebalancing();

        // Verify winner's stake was slashed (set to 0)
        assertEq(portfolio.stakes(mm1), 0);
    }

    function test_TimeoutRebalancing_CurrentStateRemainsUnchanged() public {
        // Setup portfolio with token2 initially, propose rebalance without it
        address[] memory initialTokens = new address[](3);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);
        initialTokens[2] = address(token2);

        uint256[] memory initialWeights = new uint256[](3);
        initialWeights[0] = 100;
        initialWeights[1] = 200;
        initialWeights[2] = 150;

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

        // Initial LP deposit
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2);
        token2.transfer(lp1, (lpDepositAmount * 150) / 100); // 1.5x using integer math

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        token2.approve(address(portfolio), (lpDepositAmount * 150) / 100);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // MM stakes
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Propose rebalance to only 2 tokens (removing token2)
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM submits and reveals bid
        uint256 bidAmount = 5e17;
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Record current state before timeout
        address[] memory currentTokensBefore = portfolio.getTokens();
        uint256[] memory currentWeightsBefore = portfolio.getWeights();

        // Wait for rebalancing duration to elapse
        vm.warp(block.timestamp + REBALANCING_DURATION);

        // Call timeoutRebalancing
        portfolio.timeoutRebalancing();

        // Verify current state remains unchanged (still 3 tokens)
        address[] memory currentTokensAfter = portfolio.getTokens();
        uint256[] memory currentWeightsAfter = portfolio.getWeights();

        assertEq(currentTokensAfter.length, 3);
        assertEq(currentTokensAfter[0], currentTokensBefore[0]);
        assertEq(currentTokensAfter[1], currentTokensBefore[1]);
        assertEq(currentTokensAfter[2], currentTokensBefore[2]);

        assertEq(currentWeightsAfter.length, 3);
        assertEq(currentWeightsAfter[0], currentWeightsBefore[0]);
        assertEq(currentWeightsAfter[1], currentWeightsBefore[1]);
        assertEq(currentWeightsAfter[2], currentWeightsBefore[2]);
    }

    function test_TimeoutRebalancing_TransitionsToIdle() public {
        // Setup portfolio and get to REBALANCING state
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

        // Initial LP deposit
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // MM stakes
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Propose rebalance
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM submits and reveals bid
        uint256 bidAmount = 5e17;
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Verify we're in REBALANCING state
        assertEq(uint256(portfolio.auctionState()), 3); // 3 = REBALANCING

        // Wait for rebalancing duration to elapse
        vm.warp(block.timestamp + REBALANCING_DURATION);

        // Call timeoutRebalancing
        portfolio.timeoutRebalancing();

        // Verify state transitioned to IDLE
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE

        // Verify auction data cleaned up
        assertEq(portfolio.currentWinner(), address(0));
        assertEq(portfolio.winningBid(), 0);

        address[] memory bidders = portfolio.getCurrentAuctionBidders();
        assertEq(bidders.length, 0);

        address[] memory futureTokens = portfolio.getFutureTokens();
        assertEq(futureTokens.length, 0);

        uint256[] memory futureWeights = portfolio.getFutureWeights();
        assertEq(futureWeights.length, 0);
    }

    function test_TimeoutRebalancing_ClearsHasActiveBidFlags() public {
        // Setup with two market makers
        address mm2 = address(0x3);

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

        // Initial LP deposit
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // Both MMs stake
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        stakingToken.transfer(mm2, MINIMUM_STAKE);

        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        vm.startPrank(mm2);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Propose rebalance
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Both MMs submit bids
        uint256 bidAmount1 = 5e17;
        bytes32 salt1 = keccak256("secret1");
        bytes32 bidHash1 = keccak256(abi.encodePacked(bidAmount1, salt1));

        uint256 bidAmount2 = 4e17;
        bytes32 salt2 = keccak256("secret2");
        bytes32 bidHash2 = keccak256(abi.encodePacked(bidAmount2, salt2));

        vm.prank(mm1);
        portfolio.submitBid(bidHash1);

        vm.prank(mm2);
        portfolio.submitBid(bidHash2);

        // Verify hasActiveBid is true for both
        assertEq(portfolio.hasActiveBid(mm1), true);
        assertEq(portfolio.hasActiveBid(mm2), true);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Both reveal
        vm.prank(mm1);
        portfolio.revealBid(bidAmount1, salt1);

        vm.prank(mm2);
        portfolio.revealBid(bidAmount2, salt2);

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Wait for rebalancing duration to elapse
        vm.warp(block.timestamp + REBALANCING_DURATION);

        // Call timeoutRebalancing
        portfolio.timeoutRebalancing();

        // Verify hasActiveBid is cleared for both MMs
        assertEq(portfolio.hasActiveBid(mm1), false);
        assertEq(portfolio.hasActiveBid(mm2), false);

        // Verify both MMs can now unstake (hasActiveBid was blocking this)
        // mm2 was the winner (lower bid 4e17 < 5e17) and got slashed
        assertEq(portfolio.stakes(mm2), 0);

        // mm1 wasn't the winner, still has stake and can unstake
        vm.prank(mm1);
        portfolio.unstake(MINIMUM_STAKE);

        assertEq(portfolio.stakes(mm1), 0); // Successfully unstaked
    }

    function test_TimeoutRebalancing_RevertsBeforeTimeout() public {
        // Setup portfolio and get to REBALANCING state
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

        // Initial LP deposit
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // MM stakes
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Propose rebalance
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM submits and reveals bid
        uint256 bidAmount = 5e17;
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Try to call timeoutRebalancing before timeout (should revert)
        vm.warp(block.timestamp + REBALANCING_DURATION - 1); // 1 second before timeout

        vm.expectRevert("Timeout not reached");
        portfolio.timeoutRebalancing();
    }

    function test_TimeoutRebalancing_RevertsWhenNotInRebalancingState() public {
        // Setup portfolio in IDLE state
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

        // Verify we're in IDLE state
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE

        // Try to call timeoutRebalancing in IDLE state (should revert)
        vm.expectRevert("Must be in REBALANCING state");
        portfolio.timeoutRebalancing();
    }

    // ============================================
    // Phase 14: Comprehensive Cleanup Tests
    // ============================================

    function test_AddTokens_ClearsAllAuctionStateAllowingUnstake() public {
        // Setup: Two market makers
        address mm2 = address(0x3);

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

        // Initial LP deposit
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // Both MMs stake
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        stakingToken.transfer(mm2, MINIMUM_STAKE);

        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        vm.startPrank(mm2);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Manager proposes rebalance
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Both MMs submit bids
        uint256 bidAmount1 = 5e17; // 50%
        bytes32 salt1 = keccak256("secret1");
        bytes32 bidHash1 = keccak256(abi.encodePacked(bidAmount1, salt1));

        uint256 bidAmount2 = 4e17; // 40% - lower bid, will win
        bytes32 salt2 = keccak256("secret2");
        bytes32 bidHash2 = keccak256(abi.encodePacked(bidAmount2, salt2));

        vm.prank(mm1);
        portfolio.submitBid(bidHash1);

        vm.prank(mm2);
        portfolio.submitBid(bidHash2);

        // Verify hasActiveBid is true for both
        assertEq(portfolio.hasActiveBid(mm1), true);
        assertEq(portfolio.hasActiveBid(mm2), true);

        // Advance to REVEAL_BIDS
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Both reveal
        vm.prank(mm1);
        portfolio.revealBid(bidAmount1, salt1);

        vm.prank(mm2);
        portfolio.revealBid(bidAmount2, salt2);

        // Advance to REBALANCING
        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Winner (mm2) calls addTokens with correct amounts (no rebalancing needed, just verification)
        address[] memory tokensAdded = new address[](2);
        tokensAdded[0] = address(token0);
        tokensAdded[1] = address(token1);

        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 0; // No additional tokens needed
        amounts[1] = 0;

        vm.prank(mm2);
        portfolio.addTokens(tokensAdded, amounts);

        // ========================================
        // Verify complete cleanup after addTokens
        // ========================================

        // Verify state is IDLE
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE

        // Verify hasActiveBid cleared for BOTH MMs
        assertEq(portfolio.hasActiveBid(mm1), false);
        assertEq(portfolio.hasActiveBid(mm2), false);

        // Verify currentAuctionBidders array emptied
        address[] memory bidders = portfolio.getCurrentAuctionBidders();
        assertEq(bidders.length, 0);

        // Verify both MMs can now unstake (proving hasActiveBid was cleared)
        // mm1 wasn't the winner, still has full stake
        vm.prank(mm1);
        portfolio.unstake(MINIMUM_STAKE);
        assertEq(portfolio.stakes(mm1), 0);

        // mm2 was the winner and received LP tokens as reward, still has stake
        vm.prank(mm2);
        portfolio.unstake(MINIMUM_STAKE);
        assertEq(portfolio.stakes(mm2), 0);
    }
}
