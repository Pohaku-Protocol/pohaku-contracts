// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./PortfolioBase.t.sol";

// Domain: Market maker staking and unstaking
contract PortfolioStakingTest is PortfolioBase {
    function test_MMCanStakeTokens() public {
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

        uint256 stakeAmount = 5000 * 10**18;

        // Transfer staking tokens to mm1
        stakingToken.transfer(mm1, stakeAmount);

        // MM1 stakes tokens
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        portfolio.stake(stakeAmount);
        vm.stopPrank();

        // Verify stake balance
        assertEq(portfolio.stakes(mm1), stakeAmount);
        assertEq(stakingToken.balanceOf(address(portfolio)), stakeAmount);
        assertEq(stakingToken.balanceOf(mm1), 0);
    }

    function test_MMCanUnstakeWhenNoActiveBid() public {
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

        uint256 stakeAmount = 5000 * 10**18;
        uint256 unstakeAmount = 2000 * 10**18;

        // Transfer and stake
        stakingToken.transfer(mm1, stakeAmount);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        portfolio.stake(stakeAmount);

        // Unstake
        portfolio.unstake(unstakeAmount);
        vm.stopPrank();

        // Verify balances
        assertEq(portfolio.stakes(mm1), stakeAmount - unstakeAmount);
        assertEq(stakingToken.balanceOf(mm1), unstakeAmount);
        assertEq(stakingToken.balanceOf(address(portfolio)), stakeAmount - unstakeAmount);
    }

    function test_RevertIf_UnstakeMoreThanStaked() public {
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

        uint256 stakeAmount = 1000 * 10**18;
        uint256 unstakeAmount = 2000 * 10**18;

        // Stake tokens
        stakingToken.transfer(mm1, stakeAmount);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        portfolio.stake(stakeAmount);

        // Try to unstake more than staked
        vm.expectRevert("Insufficient stake");
        portfolio.unstake(unstakeAmount);
        vm.stopPrank();
    }

    function test_RevertIf_UnstakeWithActiveBid() public {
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

        // MM1 stakes tokens
        uint256 stakeAmount = MINIMUM_STAKE * 2;
        stakingToken.transfer(mm1, stakeAmount);
        vm.startPrank(mm1);
        stakingToken.approve(address(portfolio), stakeAmount);
        portfolio.stake(stakeAmount);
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

        // Verify hasActiveBid is true
        assertTrue(portfolio.hasActiveBid(mm1));

        // Try to unstake while having active bid
        vm.prank(mm1);
        vm.expectRevert("Cannot unstake with active bid");
        portfolio.unstake(MINIMUM_STAKE);
    }
}
