// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./PortfolioBase.t.sol";

// Domain: Deployment and constructor validation
contract PortfolioDeploymentTest is PortfolioBase {
    function test_DeploysWithCorrectInitialState() public {
        address[] memory initialTokens = new address[](3);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);
        initialTokens[2] = address(token2);

        uint256[] memory initialWeights = new uint256[](3);
        initialWeights[0] = 100;
        initialWeights[1] = 200;
        initialWeights[2] = 300;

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

        // Verify manager
        assertEq(portfolio.manager(), manager);

        // Verify tokens
        address[] memory portfolioTokens = portfolio.getTokens();
        assertEq(portfolioTokens.length, 3);
        assertEq(portfolioTokens[0], address(token0));
        assertEq(portfolioTokens[1], address(token1));
        assertEq(portfolioTokens[2], address(token2));

        // Verify weights
        uint256[] memory portfolioWeights = portfolio.getWeights();
        assertEq(portfolioWeights.length, 3);
        assertEq(portfolioWeights[0], 100);
        assertEq(portfolioWeights[1], 200);
        assertEq(portfolioWeights[2], 300);

        // Verify auction state is IDLE
        assertEq(uint256(portfolio.auctionState()), 0); // 0 = IDLE
    }

    function test_LPTokenHasCorrectNameAndSymbol() public {
        address[] memory initialTokens = new address[](2);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);

        uint256[] memory initialWeights = new uint256[](2);
        initialWeights[0] = 100;
        initialWeights[1] = 200;

        portfolio = new Portfolio(
            "My Portfolio Token",
            "MPT",
            initialTokens,
            initialWeights,
            address(stakingToken),
            SUBMIT_BID_DURATION,
            REVEAL_BID_DURATION,
            REBALANCING_DURATION,
            TOLERANCE,
            MINIMUM_STAKE
        );

        assertEq(portfolio.name(), "My Portfolio Token");
        assertEq(portfolio.symbol(), "MPT");
        assertEq(portfolio.decimals(), 18);
    }

    function test_RevertIf_DuplicateTokenAddresses() public {
        address[] memory initialTokens = new address[](3);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);
        initialTokens[2] = address(token0); // Duplicate

        uint256[] memory initialWeights = new uint256[](3);
        initialWeights[0] = 100;
        initialWeights[1] = 200;
        initialWeights[2] = 300;

        vm.expectRevert("Duplicate token address");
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
    }

    function test_RevertIf_EmptyArrays() public {
        address[] memory initialTokens = new address[](0);
        uint256[] memory initialWeights = new uint256[](0);

        vm.expectRevert("Arrays cannot be empty");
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
    }

    function test_RevertIf_ArrayLengthMismatch() public {
        address[] memory initialTokens = new address[](3);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);
        initialTokens[2] = address(token2);

        uint256[] memory initialWeights = new uint256[](2);
        initialWeights[0] = 100;
        initialWeights[1] = 200;

        vm.expectRevert("Array lengths must match");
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
    }

    function test_RevertIf_ZeroWeight() public {
        address[] memory initialTokens = new address[](3);
        initialTokens[0] = address(token0);
        initialTokens[1] = address(token1);
        initialTokens[2] = address(token2);

        uint256[] memory initialWeights = new uint256[](3);
        initialWeights[0] = 100;
        initialWeights[1] = 0; // Zero weight
        initialWeights[2] = 300;

        vm.expectRevert("Weight cannot be zero");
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
    }
}
