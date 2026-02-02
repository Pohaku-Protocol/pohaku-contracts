// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./PortfolioBase.t.sol";

// Domain: Auction mechanics (propose, submit, reveal, advance)
contract PortfolioAuctionTest is PortfolioBase {

    // Phase 7: Manager Proposes Rebalance tests
    function test_ManagerCanProposeRebalance() public {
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

        // Prepare new tokens and weights
        address[] memory newTokens = new address[](3);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);
        newTokens[2] = address(token2);

        uint256[] memory newWeights = new uint256[](3);
        newWeights[0] = 150;
        newWeights[1] = 250;
        newWeights[2] = 350;

        // Manager proposes rebalance
        portfolio.proposeRebalance(newTokens, newWeights);

        // Verify futureTokens set correctly
        address[] memory futureTokens = portfolio.getFutureTokens();
        assertEq(futureTokens.length, 3);
        assertEq(futureTokens[0], address(token0));
        assertEq(futureTokens[1], address(token1));
        assertEq(futureTokens[2], address(token2));

        // Verify futureWeights set correctly
        uint256[] memory futureWeights = portfolio.getFutureWeights();
        assertEq(futureWeights.length, 3);
        assertEq(futureWeights[0], 150);
        assertEq(futureWeights[1], 250);
        assertEq(futureWeights[2], 350);

        // Verify state transitioned to SUBMIT_BIDS
        assertEq(uint256(portfolio.auctionState()), 1); // 1 = SUBMIT_BIDS

        // Verify auctionStartTime was recorded
        assertEq(portfolio.auctionStartTime(), block.timestamp);
    }

    function test_RevertIf_NonManagerCallsProposeRebalance() public {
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

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token2);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 150;
        newWeights[1] = 250;

        // Non-manager tries to propose rebalance
        vm.prank(mm1);
        vm.expectRevert("Only manager can call");
        portfolio.proposeRebalance(newTokens, newWeights);
    }

    function test_RevertIf_ProposeRebalanceNotInIdleState() public {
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

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token2);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 150;
        newWeights[1] = 250;

        // First proposal (should succeed)
        portfolio.proposeRebalance(newTokens, newWeights);

        // Verify we're now in SUBMIT_BIDS state
        assertEq(uint256(portfolio.auctionState()), 1); // 1 = SUBMIT_BIDS

        // Try to propose again while not in IDLE state
        vm.expectRevert("Must be in IDLE state");
        portfolio.proposeRebalance(newTokens, newWeights);
    }

    function test_RevertIf_ProposeRebalanceEmptyArrays() public {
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

        address[] memory newTokens = new address[](0);
        uint256[] memory newWeights = new uint256[](0);

        vm.expectRevert("Arrays cannot be empty");
        portfolio.proposeRebalance(newTokens, newWeights);
    }

    function test_RevertIf_ProposeRebalanceArrayLengthMismatch() public {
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

        address[] memory newTokens = new address[](3);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);
        newTokens[2] = address(token2);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 150;
        newWeights[1] = 250;

        vm.expectRevert("Array lengths must match");
        portfolio.proposeRebalance(newTokens, newWeights);
    }

    function test_RevertIf_ProposeRebalanceZeroWeight() public {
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

        address[] memory newTokens = new address[](3);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);
        newTokens[2] = address(token2);

        uint256[] memory newWeights = new uint256[](3);
        newWeights[0] = 150;
        newWeights[1] = 0; // Zero weight
        newWeights[2] = 350;

        vm.expectRevert("Weight cannot be zero");
        portfolio.proposeRebalance(newTokens, newWeights);
    }

    function test_RevertIf_ProposeRebalanceDuplicateTokens() public {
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

        address[] memory newTokens = new address[](3);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);
        newTokens[2] = address(token0); // Duplicate

        uint256[] memory newWeights = new uint256[](3);
        newWeights[0] = 150;
        newWeights[1] = 250;
        newWeights[2] = 350;

        vm.expectRevert("Duplicate token address");
        portfolio.proposeRebalance(newTokens, newWeights);
    }

    // Phase 8: Auction - Submit Bids tests
    function test_MMCanSubmitBidWithSufficientStake() public {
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

        // MM1 stakes sufficient tokens
        uint256 stakeAmount = MINIMUM_STAKE;
        stakingToken.transfer(mm1, stakeAmount);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        portfolio.stake(stakeAmount);
        vm.stopPrank();

        // Manager proposes rebalance
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token2);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 150;
        newWeights[1] = 250;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM1 submits bid
        uint256 bidAmount = 5e17; // 0.5 = 50%
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Verify bid stored
        assertEq(portfolio.sealedBids(mm1), bidHash);

        // Verify hasActiveBid set to true
        assertTrue(portfolio.hasActiveBid(mm1));

        // Verify mm1 added to currentAuctionBidders
        address[] memory bidders = portfolio.getCurrentAuctionBidders();
        assertEq(bidders.length, 1);
        assertEq(bidders[0], mm1);
    }

    function test_SubmitBidStoresBidHashCorrectly() public {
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

        // Setup: MM1 stakes and manager proposes
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Create bid hash
        uint256 bidAmount = 3e17; // 0.3 = 30%
        bytes32 salt = keccak256("my-secret-salt");
        bytes32 expectedHash = keccak256(abi.encodePacked(bidAmount, salt));

        // Submit bid
        vm.prank(mm1);
        portfolio.submitBid(expectedHash);

        // Verify exact hash match
        assertEq(portfolio.sealedBids(mm1), expectedHash);
    }

    function test_SubmitBidSetsHasActiveBidToTrue() public {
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

        // Setup
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Verify hasActiveBid is false before submitting
        assertFalse(portfolio.hasActiveBid(mm1));

        // Submit bid
        bytes32 bidHash = keccak256(abi.encodePacked(uint256(1e17), keccak256("salt")));
        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Verify hasActiveBid is now true
        assertTrue(portfolio.hasActiveBid(mm1));
    }

    function test_RevertIf_SubmitBidNotInSubmitBidsState() public {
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

        // Setup: MM1 stakes
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        // Try to submit bid while in IDLE state (no auction started)
        bytes32 bidHash = keccak256(abi.encodePacked(uint256(1e17), keccak256("salt")));
        vm.prank(mm1);
        vm.expectRevert("Must be in SUBMIT_BIDS state");
        portfolio.submitBid(bidHash);
    }

    function test_RevertIf_SubmitBidWithInsufficientStake() public {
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

        // Manager proposes rebalance
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM1 has insufficient stake (less than MINIMUM_STAKE)
        uint256 insufficientStake = MINIMUM_STAKE - 1;
        stakingToken.transfer(mm1, insufficientStake);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), insufficientStake);
        portfolio.stake(insufficientStake);

        // Try to submit bid with insufficient stake
        bytes32 bidHash = keccak256(abi.encodePacked(uint256(1e17), keccak256("salt")));
        vm.expectRevert("Insufficient stake");
        portfolio.submitBid(bidHash);
        vm.stopPrank();
    }

    function test_OverwritingPreviousBidIsAllowed() public {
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

        // Setup
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Submit first bid
        bytes32 firstBidHash = keccak256(abi.encodePacked(uint256(5e17), keccak256("salt1")));
        vm.prank(mm1);
        portfolio.submitBid(firstBidHash);

        // Verify first bid stored
        assertEq(portfolio.sealedBids(mm1), firstBidHash);

        // Verify only one bidder in array
        address[] memory bidders = portfolio.getCurrentAuctionBidders();
        assertEq(bidders.length, 1);

        // Submit second bid (overwrite)
        bytes32 secondBidHash = keccak256(abi.encodePacked(uint256(3e17), keccak256("salt2")));
        vm.prank(mm1);
        portfolio.submitBid(secondBidHash);

        // Verify second bid replaced first
        assertEq(portfolio.sealedBids(mm1), secondBidHash);

        // Verify still only one bidder in array (no duplicate)
        bidders = portfolio.getCurrentAuctionBidders();
        assertEq(bidders.length, 1);
        assertEq(bidders[0], mm1);
    }

    // Phase 9: Auction - Advance to Reveal Phase tests
    function test_AnyoneCanAdvanceFromSubmitBidsAfterDuration() public {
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

        // MM1 stakes and submits bid
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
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

        // MM1 submits bid
        bytes32 bidHash = keccak256(abi.encodePacked(uint256(1e17), keccak256("salt")));
        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Fast forward time past submitBidDuration
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);

        // Anyone (lp1) can call advanceFromSubmitBids
        vm.prank(lp1);
        portfolio.advanceFromSubmitBids();

        // Verify state transitioned to REVEAL_BIDS
        assertEq(uint256(portfolio.auctionState()), 2); // 2 = REVEAL_BIDS
    }

    function test_AdvanceFromSubmitBidsTransitionsToRevealBids() public {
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

        // Setup: MM1 stakes and submits bid
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        bytes32 bidHash = keccak256(abi.encodePacked(uint256(1e17), keccak256("salt")));
        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Verify initial state is SUBMIT_BIDS
        assertEq(uint256(portfolio.auctionState()), 1); // 1 = SUBMIT_BIDS

        // Fast forward and advance
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Verify state is now REVEAL_BIDS
        assertEq(uint256(portfolio.auctionState()), 2); // 2 = REVEAL_BIDS

        // Verify auctionStartTime was updated
        assertEq(portfolio.auctionStartTime(), block.timestamp);
    }

    function test_RevertIf_AdvanceFromSubmitBidsBeforeDurationElapsed() public {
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

        // Setup: MM1 stakes and submits bid
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        bytes32 bidHash = keccak256(abi.encodePacked(uint256(1e17), keccak256("salt")));
        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Try to advance before duration elapsed (only 30 minutes when need 1 hour)
        vm.warp(block.timestamp + 30 minutes);

        vm.expectRevert("Duration not elapsed");
        portfolio.advanceFromSubmitBids();
    }

    function test_AdvanceFromSubmitBidsWithNoBiddersTransitionsToIdle() public {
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

        // Manager proposes rebalance but NO bidders submit
        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Verify in SUBMIT_BIDS state
        assertEq(uint256(portfolio.auctionState()), 1); // 1 = SUBMIT_BIDS

        // Fast forward past duration
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);

        // Advance with no bidders
        portfolio.advanceFromSubmitBids();

        // Verify state transitioned back to IDLE
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE

        // Verify future state was cleaned up
        address[] memory futureTokens = portfolio.getFutureTokens();
        assertEq(futureTokens.length, 0);

        uint256[] memory futureWeights = portfolio.getFutureWeights();
        assertEq(futureWeights.length, 0);
    }

    // Phase 10: Auction - Reveal Bids tests
    function test_BidderCanRevealWithCorrectBidAmountAndSalt() public {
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

        // Setup: MM1 stakes and submits bid
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Submit sealed bid
        uint256 bidAmount = 5e17; // 0.5 = 50%
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Advance to REVEAL_BIDS
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Reveal bid with correct bidAmount and salt
        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        // Verify hasRevealed is true
        assertTrue(portfolio.hasRevealed(mm1));
    }

    function test_RevealBidHashVerificationWorks() public {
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

        // Setup
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Submit bid with specific hash
        uint256 bidAmount = 3e17; // 0.3 = 30%
        bytes32 salt = keccak256("my-secret-salt");
        bytes32 expectedHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(expectedHash);

        // Advance to REVEAL_BIDS
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Reveal should succeed with matching bidAmount and salt
        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        assertTrue(portfolio.hasRevealed(mm1));
    }

    function test_RevealBidTracksLowestBidAndWinner() public {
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

        // Setup: Two market makers stake and submit bids
        address mm2 = address(0x5);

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

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // MM1 bids 50%
        uint256 mm1BidAmount = 5e17;
        bytes32 mm1Salt = keccak256("mm1-salt");
        bytes32 mm1Hash = keccak256(abi.encodePacked(mm1BidAmount, mm1Salt));

        vm.prank(mm1);
        portfolio.submitBid(mm1Hash);

        // MM2 bids 30% (lower = wins)
        uint256 mm2BidAmount = 3e17;
        bytes32 mm2Salt = keccak256("mm2-salt");
        bytes32 mm2Hash = keccak256(abi.encodePacked(mm2BidAmount, mm2Salt));

        vm.prank(mm2);
        portfolio.submitBid(mm2Hash);

        // Advance to REVEAL_BIDS
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // MM1 reveals first (50%)
        vm.prank(mm1);
        portfolio.revealBid(mm1BidAmount, mm1Salt);

        // Verify MM1 is current winner
        assertEq(portfolio.currentWinner(), mm1);
        assertEq(portfolio.winningBid(), mm1BidAmount);

        // MM2 reveals second with lower bid (30%)
        vm.prank(mm2);
        portfolio.revealBid(mm2BidAmount, mm2Salt);

        // Verify MM2 is now winner (lower bid wins)
        assertEq(portfolio.currentWinner(), mm2);
        assertEq(portfolio.winningBid(), mm2BidAmount);
    }

    function test_RevealBidSetsHasRevealedToTrue() public {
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

        // Setup
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        uint256 bidAmount = 4e17;
        bytes32 salt = keccak256("salt");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Verify hasRevealed is false before revealing
        assertFalse(portfolio.hasRevealed(mm1));

        // Reveal
        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        // Verify hasRevealed is now true
        assertTrue(portfolio.hasRevealed(mm1));
    }

    function test_RevertIf_RevealBidNotInRevealBidsState() public {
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

        // Setup
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        uint256 bidAmount = 4e17;
        bytes32 salt = keccak256("salt");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Try to reveal while still in SUBMIT_BIDS state (before advancing)
        vm.prank(mm1);
        vm.expectRevert("Must be in REVEAL_BIDS state");
        portfolio.revealBid(bidAmount, salt);
    }

    function test_RevertIf_NonBidderTriesToReveal() public {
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

        // Setup: MM1 stakes and submits bid
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        uint256 bidAmount = 4e17;
        bytes32 salt = keccak256("salt");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Non-bidder (lp1) tries to reveal
        vm.prank(lp1);
        vm.expectRevert("Must have submitted bid");
        portfolio.revealBid(bidAmount, salt);
    }

    function test_RevertIf_RevealWithWrongBidAmount() public {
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

        // Setup
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Submit bid with 40%
        uint256 correctBidAmount = 4e17;
        bytes32 salt = keccak256("salt");
        bytes32 bidHash = keccak256(abi.encodePacked(correctBidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Try to reveal with wrong bidAmount (30% instead of 40%)
        uint256 wrongBidAmount = 3e17;
        vm.prank(mm1);
        vm.expectRevert("Invalid reveal");
        portfolio.revealBid(wrongBidAmount, salt);
    }

    function test_RevertIf_RevealWithWrongSalt() public {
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

        // Setup
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        // Submit bid with specific salt
        uint256 bidAmount = 4e17;
        bytes32 correctSalt = keccak256("correct-salt");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, correctSalt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Try to reveal with wrong salt
        bytes32 wrongSalt = keccak256("wrong-salt");
        vm.prank(mm1);
        vm.expectRevert("Invalid reveal");
        portfolio.revealBid(bidAmount, wrongSalt);
    }

    // ============================================
    // Phase 11: Advance from Reveal Bids Tests
    // ============================================

    function test_AdvanceFromRevealBidsAfterDurationElapsed() public {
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

        // Setup: MM1 stakes, proposes rebalance, submits bid, and reveals
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        uint256 bidAmount = 5e17;
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        // Advance to REVEAL_BIDS
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // MM1 reveals
        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        // Wait for reveal duration to elapse
        vm.warp(block.timestamp + REVEAL_BID_DURATION);

        // Anyone can call advanceFromRevealBids
        address randomCaller = address(0x999);
        vm.prank(randomCaller);
        portfolio.advanceFromRevealBids();

        // Verify transition to REBALANCING state
        assertEq(uint256(portfolio.auctionState()), 3); // 3 = REBALANCING
    }

    function test_AdvanceFromRevealBidsSlashesNonRevealers() public {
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

        // Setup: MM1 and MM2 both stake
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

        // MM1 and MM2 both submit bids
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

        // Advance to REVEAL_BIDS
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Only MM1 reveals, MM2 does not
        vm.prank(mm1);
        portfolio.revealBid(bidAmount1, salt1);

        // Record stakes before advancement
        uint256 mm1StakeBefore = portfolio.stakes(mm1);

        // Wait for reveal duration
        vm.warp(block.timestamp + REVEAL_BID_DURATION);

        // Advance
        portfolio.advanceFromRevealBids();

        // Verify MM1 (revealer) still has their stake
        assertEq(portfolio.stakes(mm1), mm1StakeBefore);

        // Verify MM2 (non-revealer) was slashed (stake set to 0)
        assertEq(portfolio.stakes(mm2), 0);
    }

    function test_AdvanceFromRevealBidsTransitionsToRebalancing() public {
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

        // Setup: MM1 stakes, bids, and reveals
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        uint256 bidAmount = 5e17;
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        // Verify state before advancement
        assertEq(uint256(portfolio.auctionState()), 2); // 2 = REVEAL_BIDS

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Verify state after advancement
        assertEq(uint256(portfolio.auctionState()), 3); // 3 = REBALANCING

        // Verify winner is still set
        assertEq(portfolio.currentWinner(), mm1);
    }

    function test_AdvanceFromRevealBidsWithNoWinnerTransitionsToIdle() public {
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

        // Setup: MM1 and MM2 stake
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

        // Both MM1 and MM2 submit bids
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

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Neither MM1 nor MM2 reveals - currentWinner stays address(0)
        // Verify currentWinner is address(0)
        assertEq(portfolio.currentWinner(), address(0));

        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // Verify transition to IDLE
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE

        // Verify both non-revealers were slashed
        assertEq(portfolio.stakes(mm1), 0);
        assertEq(portfolio.stakes(mm2), 0);

        // Verify auction data cleaned up
        assertEq(portfolio.currentWinner(), address(0));
        assertEq(portfolio.winningBid(), 0);
        assertEq(portfolio.getFutureTokens().length, 0);
    }

    function test_RevertIf_AdvanceFromRevealBidsBeforeDurationElapsed() public {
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

        // Setup
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        address[] memory newTokens = new address[](2);
        newTokens[0] = address(token0);
        newTokens[1] = address(token1);

        uint256[] memory newWeights = new uint256[](2);
        newWeights[0] = 100;
        newWeights[1] = 200;

        portfolio.proposeRebalance(newTokens, newWeights);

        uint256 bidAmount = 5e17;
        bytes32 salt = keccak256("secret");
        bytes32 bidHash = keccak256(abi.encodePacked(bidAmount, salt));

        vm.prank(mm1);
        portfolio.submitBid(bidHash);

        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        vm.prank(mm1);
        portfolio.revealBid(bidAmount, salt);

        // Try to advance before duration elapsed (only 5 minutes passed, need 30)
        vm.warp(block.timestamp + 5 minutes);

        vm.expectRevert("Duration not elapsed");
        portfolio.advanceFromRevealBids();
    }

    function test_AdvanceFromRevealBidsNoWinner_ClearsAllAuctionStateAllowingUnstake() public {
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

        // Advance to REVEAL_BIDS
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Neither MM reveals - currentWinner stays address(0)
        // Advance from REVEAL_BIDS (will slash both non-revealers)
        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // ========================================
        // Verify complete cleanup after no-winner scenario
        // ========================================

        // Verify state is IDLE
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE

        // Verify both MMs were slashed
        assertEq(portfolio.stakes(mm1), 0);
        assertEq(portfolio.stakes(mm2), 0);

        // Verify hasActiveBid cleared for BOTH MMs
        assertEq(portfolio.hasActiveBid(mm1), false);
        assertEq(portfolio.hasActiveBid(mm2), false);

        // Verify currentAuctionBidders array emptied
        address[] memory bidders = portfolio.getCurrentAuctionBidders();
        assertEq(bidders.length, 0);

        // Verify MMs cannot unstake (stakes are zero) but the hasActiveBid flag is cleared
        // This proves the cleanup happened - they're blocked by insufficient stake, not by hasActiveBid
        vm.prank(mm1);
        vm.expectRevert("Insufficient stake");
        portfolio.unstake(1);

        vm.prank(mm2);
        vm.expectRevert("Insufficient stake");
        portfolio.unstake(1);
    }

    function test_AdvanceFromRevealBidsPartialReveals_ClearsAllAuctionStateCorrectly() public {
        // Setup: Three market makers
        address mm2 = address(0x3);
        address mm3 = address(0x4);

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

        // Initial LP deposit (needed for rebalancing phase)
        uint256 lpDepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lpDepositAmount);
        token1.transfer(lp1, lpDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lpDepositAmount);
        token1.approve(address(portfolio), lpDepositAmount * 2);
        portfolio.deposit(lpDepositAmount);
        vm.stopPrank();

        // All three MMs stake
        stakingToken.transfer(mm1, MINIMUM_STAKE);
        stakingToken.transfer(mm2, MINIMUM_STAKE);
        stakingToken.transfer(mm3, MINIMUM_STAKE);

        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        vm.startPrank(mm2);
        stakingToken.approve(address(portfolio), MINIMUM_STAKE);
        portfolio.stake(MINIMUM_STAKE);
        vm.stopPrank();

        vm.startPrank(mm3);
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

        // All three MMs submit bids
        uint256 bidAmount1 = 3e17; // 30% - lowest bid, will win
        bytes32 salt1 = keccak256("secret1");
        bytes32 bidHash1 = keccak256(abi.encodePacked(bidAmount1, salt1));

        uint256 bidAmount2 = 5e17; // 50%
        bytes32 salt2 = keccak256("secret2");
        bytes32 bidHash2 = keccak256(abi.encodePacked(bidAmount2, salt2));

        uint256 bidAmount3 = 4e17; // 40%
        bytes32 salt3 = keccak256("secret3");
        bytes32 bidHash3 = keccak256(abi.encodePacked(bidAmount3, salt3));

        vm.prank(mm1);
        portfolio.submitBid(bidHash1);

        vm.prank(mm2);
        portfolio.submitBid(bidHash2);

        vm.prank(mm3);
        portfolio.submitBid(bidHash3);

        // Verify hasActiveBid is true for all three
        assertEq(portfolio.hasActiveBid(mm1), true);
        assertEq(portfolio.hasActiveBid(mm2), true);
        assertEq(portfolio.hasActiveBid(mm3), true);

        // Advance to REVEAL_BIDS
        vm.warp(block.timestamp + SUBMIT_BID_DURATION);
        portfolio.advanceFromSubmitBids();

        // Only mm1 reveals (becomes winner)
        vm.prank(mm1);
        portfolio.revealBid(bidAmount1, salt1);

        // mm2 and mm3 do NOT reveal

        // Advance to REBALANCING (will slash mm2 and mm3)
        vm.warp(block.timestamp + REVEAL_BID_DURATION);
        portfolio.advanceFromRevealBids();

        // ========================================
        // Verify partial cleanup after partial reveals
        // ========================================

        // Verify state is REBALANCING (winner exists but hasn't completed rebalancing)
        assertEq(uint256(portfolio.auctionState()), 3); // 3 = REBALANCING

        // Verify mm2 and mm3 were slashed (non-revealers)
        assertEq(portfolio.stakes(mm2), 0);
        assertEq(portfolio.stakes(mm3), 0);

        // Verify mm1 (winner) was NOT slashed
        assertEq(portfolio.stakes(mm1), MINIMUM_STAKE);

        // During REBALANCING phase, hasActiveBid should STILL be TRUE
        // (auction not complete yet - winner needs to rebalance or timeout)
        assertEq(portfolio.hasActiveBid(mm1), true);
        assertEq(portfolio.hasActiveBid(mm2), true);
        assertEq(portfolio.hasActiveBid(mm3), true);

        // Winner cannot unstake while hasActiveBid is true
        vm.prank(mm1);
        vm.expectRevert("Cannot unstake with active bid");
        portfolio.unstake(MINIMUM_STAKE);

        // Now trigger timeout to complete the auction
        vm.warp(block.timestamp + REBALANCING_DURATION);
        portfolio.timeoutRebalancing();

        // After timeout, state transitions to IDLE
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE

        // After timeout, hasActiveBid cleared for ALL three MMs
        assertEq(portfolio.hasActiveBid(mm1), false);
        assertEq(portfolio.hasActiveBid(mm2), false);
        assertEq(portfolio.hasActiveBid(mm3), false);

        // Winner was slashed by timeout, cannot unstake (stake is zero)
        assertEq(portfolio.stakes(mm1), 0);
        vm.prank(mm1);
        vm.expectRevert("Insufficient stake");
        portfolio.unstake(1);

        // Non-revealers also cannot unstake (stakes are zero)
        vm.prank(mm2);
        vm.expectRevert("Insufficient stake");
        portfolio.unstake(1);

        vm.prank(mm3);
        vm.expectRevert("Insufficient stake");
        portfolio.unstake(1);
    }
}
