// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./PortfolioBase.t.sol";

// Domain: LP deposits and withdrawals
contract PortfolioLiquidityTest is PortfolioBase {
    function test_InitialDeposit_MintsLPTokens() public {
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

        uint256 depositAmount = 1000 * 10**18;

        // Transfer tokens to lp1
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2); // weight ratio 200/100 = 2
        token2.transfer(lp1, depositAmount * 3); // weight ratio 300/100 = 3

        // LP1 deposits
        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        token2.approve(address(portfolio), depositAmount * 3);

        portfolio.deposit(depositAmount);
        vm.stopPrank();

        // Verify LP tokens minted
        assertEq(portfolio.balanceOf(lp1), depositAmount);
        assertEq(portfolio.totalSupply(), depositAmount);

        // Verify tokens transferred to portfolio
        assertEq(token0.balanceOf(address(portfolio)), depositAmount);
        assertEq(token1.balanceOf(address(portfolio)), depositAmount * 2);
        assertEq(token2.balanceOf(address(portfolio)), depositAmount * 3);

        // Verify LP balances are zero
        assertEq(token0.balanceOf(lp1), 0);
        assertEq(token1.balanceOf(lp1), 0);
        assertEq(token2.balanceOf(lp1), 0);
    }

    // Phase 5: LP Deposit (Subsequent Deposits) tests
    function test_SubsequentDeposit_MintsLPTokens() public {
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

        uint256 initialDepositAmount = 1000 * 10**18;

        // Initial deposit by lp1
        token0.transfer(lp1, initialDepositAmount);
        token1.transfer(lp1, initialDepositAmount * 2);
        token2.transfer(lp1, initialDepositAmount * 3);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), initialDepositAmount);
        token1.approve(address(portfolio), initialDepositAmount * 2);
        token2.approve(address(portfolio), initialDepositAmount * 3);
        portfolio.deposit(initialDepositAmount);
        vm.stopPrank();

        // Second deposit by lp2
        address lp2 = address(0x3);
        uint256 secondDepositAmount = 500 * 10**18;

        token0.transfer(lp2, secondDepositAmount);
        token1.transfer(lp2, secondDepositAmount * 2);
        token2.transfer(lp2, secondDepositAmount * 3);

        vm.startPrank(lp2);
        token0.approve(address(portfolio), secondDepositAmount);
        token1.approve(address(portfolio), secondDepositAmount * 2);
        token2.approve(address(portfolio), secondDepositAmount * 3);
        portfolio.deposit(secondDepositAmount);
        vm.stopPrank();

        // Verify lp2 received LP tokens
        assertEq(portfolio.balanceOf(lp2), secondDepositAmount);

        // Verify total supply increased correctly
        assertEq(portfolio.totalSupply(), initialDepositAmount + secondDepositAmount);

        // Verify portfolio balances increased correctly
        assertEq(token0.balanceOf(address(portfolio)), initialDepositAmount + secondDepositAmount);
        assertEq(token1.balanceOf(address(portfolio)), (initialDepositAmount + secondDepositAmount) * 2);
        assertEq(token2.balanceOf(address(portfolio)), (initialDepositAmount + secondDepositAmount) * 3);

        // Verify lp2's underlying token balances are zero
        assertEq(token0.balanceOf(lp2), 0);
        assertEq(token1.balanceOf(lp2), 0);
        assertEq(token2.balanceOf(lp2), 0);
    }

    function test_SubsequentDeposit_CalculatesLPTokensCorrectly() public {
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

        uint256 initialDepositAmount = 1000 * 10**18;

        // Initial deposit by lp1
        token0.transfer(lp1, initialDepositAmount);
        token1.transfer(lp1, initialDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), initialDepositAmount);
        token1.approve(address(portfolio), initialDepositAmount * 2);
        portfolio.deposit(initialDepositAmount);
        vm.stopPrank();

        // Record state before second deposit
        uint256 totalSupplyBefore = portfolio.totalSupply();
        uint256 token0BalanceBefore = token0.balanceOf(address(portfolio));

        // Second deposit by lp2 with different amount
        address lp2 = address(0x3);
        uint256 secondDepositAmount = 500 * 10**18;

        token0.transfer(lp2, secondDepositAmount);
        token1.transfer(lp2, secondDepositAmount * 2);

        vm.startPrank(lp2);
        token0.approve(address(portfolio), secondDepositAmount);
        token1.approve(address(portfolio), secondDepositAmount * 2);
        portfolio.deposit(secondDepositAmount);
        vm.stopPrank();

        // Calculate expected LP tokens using formula: (amount * totalSupply) / balance
        uint256 expectedLPTokens = (secondDepositAmount * totalSupplyBefore) / token0BalanceBefore;

        // Verify LP tokens minted matches formula
        assertEq(portfolio.balanceOf(lp2), expectedLPTokens);

        // With our test values: (500 * 1000) / 1000 = 500
        assertEq(expectedLPTokens, 500 * 10**18);
    }

    function test_SubsequentDeposit_TransfersAllTokensInRatio() public {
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

        uint256 initialDepositAmount = 1000 * 10**18;

        // Initial deposit by lp1
        token0.transfer(lp1, initialDepositAmount);
        token1.transfer(lp1, initialDepositAmount * 2);
        token2.transfer(lp1, initialDepositAmount * 3);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), initialDepositAmount);
        token1.approve(address(portfolio), initialDepositAmount * 2);
        token2.approve(address(portfolio), initialDepositAmount * 3);
        portfolio.deposit(initialDepositAmount);
        vm.stopPrank();

        // Record balances before second deposit
        uint256 portfolio0BalanceBefore = token0.balanceOf(address(portfolio));
        uint256 portfolio1BalanceBefore = token1.balanceOf(address(portfolio));
        uint256 portfolio2BalanceBefore = token2.balanceOf(address(portfolio));

        // Second deposit by lp2
        address lp2 = address(0x3);
        uint256 secondDepositAmount = 1000 * 10**18;

        token0.transfer(lp2, secondDepositAmount);
        token1.transfer(lp2, secondDepositAmount * 2);
        token2.transfer(lp2, secondDepositAmount * 3);

        vm.startPrank(lp2);
        token0.approve(address(portfolio), secondDepositAmount);
        token1.approve(address(portfolio), secondDepositAmount * 2);
        token2.approve(address(portfolio), secondDepositAmount * 3);
        portfolio.deposit(secondDepositAmount);
        vm.stopPrank();

        // Verify portfolio received correct amounts according to weights
        // weights[0] = 100, weights[1] = 200, weights[2] = 300
        // For token0 amount of 1000, token1 should be 2000 and token2 should be 3000
        assertEq(token0.balanceOf(address(portfolio)), portfolio0BalanceBefore + secondDepositAmount);
        assertEq(token1.balanceOf(address(portfolio)), portfolio1BalanceBefore + (secondDepositAmount * 2));
        assertEq(token2.balanceOf(address(portfolio)), portfolio2BalanceBefore + (secondDepositAmount * 3));
    }

    function test_SubsequentDeposit_PreservesTokenRatios() public {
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

        uint256 initialDepositAmount = 1000 * 10**18;

        // Initial deposit by lp1
        token0.transfer(lp1, initialDepositAmount);
        token1.transfer(lp1, initialDepositAmount * 2);
        token2.transfer(lp1, initialDepositAmount * 3);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), initialDepositAmount);
        token1.approve(address(portfolio), initialDepositAmount * 2);
        token2.approve(address(portfolio), initialDepositAmount * 3);
        portfolio.deposit(initialDepositAmount);
        vm.stopPrank();

        // Record token ratios before second deposit
        uint256 balance0Before = token0.balanceOf(address(portfolio));
        uint256 balance1Before = token1.balanceOf(address(portfolio));
        uint256 balance2Before = token2.balanceOf(address(portfolio));

        // Calculate ratios: token1/token0 and token2/token0
        uint256 ratio1To0Before = (balance1Before * 1e18) / balance0Before;
        uint256 ratio2To0Before = (balance2Before * 1e18) / balance0Before;

        // Second deposit by lp2
        address lp2 = address(0x3);
        uint256 secondDepositAmount = 750 * 10**18;

        token0.transfer(lp2, secondDepositAmount);
        token1.transfer(lp2, secondDepositAmount * 2);
        token2.transfer(lp2, secondDepositAmount * 3);

        vm.startPrank(lp2);
        token0.approve(address(portfolio), secondDepositAmount);
        token1.approve(address(portfolio), secondDepositAmount * 2);
        token2.approve(address(portfolio), secondDepositAmount * 3);
        portfolio.deposit(secondDepositAmount);
        vm.stopPrank();

        // Record token ratios after second deposit
        uint256 balance0After = token0.balanceOf(address(portfolio));
        uint256 balance1After = token1.balanceOf(address(portfolio));
        uint256 balance2After = token2.balanceOf(address(portfolio));

        // Calculate ratios: token1/token0 and token2/token0
        uint256 ratio1To0After = (balance1After * 1e18) / balance0After;
        uint256 ratio2To0After = (balance2After * 1e18) / balance0After;

        // Verify ratios remain exactly the same (critical invariant)
        assertEq(ratio1To0After, ratio1To0Before);
        assertEq(ratio2To0After, ratio2To0Before);

        // Verify the actual ratio values match expected weights
        // weight1/weight0 = 200/100 = 2, so ratio should be 2e18
        assertEq(ratio1To0After, 2e18);
        // weight2/weight0 = 300/100 = 3, so ratio should be 3e18
        assertEq(ratio2To0After, 3e18);
    }

    function test_MultipleSubsequentDeposits_MaintainInvariants() public {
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

        uint256 initialDepositAmount = 1000 * 10**18;

        // Initial deposit by lp1
        token0.transfer(lp1, initialDepositAmount);
        token1.transfer(lp1, initialDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), initialDepositAmount);
        token1.approve(address(portfolio), initialDepositAmount * 2);
        portfolio.deposit(initialDepositAmount);
        vm.stopPrank();

        // Verify initial state
        assertEq(portfolio.balanceOf(lp1), initialDepositAmount);
        assertEq(portfolio.totalSupply(), initialDepositAmount);

        // Second deposit by lp2
        address lp2 = address(0x3);
        uint256 lp2DepositAmount = 500 * 10**18;

        token0.transfer(lp2, lp2DepositAmount);
        token1.transfer(lp2, lp2DepositAmount * 2);

        vm.startPrank(lp2);
        token0.approve(address(portfolio), lp2DepositAmount);
        token1.approve(address(portfolio), lp2DepositAmount * 2);
        portfolio.deposit(lp2DepositAmount);
        vm.stopPrank();

        // Verify state after lp2 deposit
        assertEq(portfolio.balanceOf(lp2), lp2DepositAmount);
        assertEq(portfolio.totalSupply(), initialDepositAmount + lp2DepositAmount);

        // Verify ratios maintained
        uint256 balance0 = token0.balanceOf(address(portfolio));
        uint256 balance1 = token1.balanceOf(address(portfolio));
        uint256 ratio = (balance1 * 1e18) / balance0;
        assertEq(ratio, 2e18);

        // Third deposit by lp3
        address lp3 = address(0x4);
        uint256 lp3DepositAmount = 250 * 10**18;

        token0.transfer(lp3, lp3DepositAmount);
        token1.transfer(lp3, lp3DepositAmount * 2);

        vm.startPrank(lp3);
        token0.approve(address(portfolio), lp3DepositAmount);
        token1.approve(address(portfolio), lp3DepositAmount * 2);
        portfolio.deposit(lp3DepositAmount);
        vm.stopPrank();

        // Verify state after lp3 deposit
        assertEq(portfolio.balanceOf(lp3), lp3DepositAmount);
        assertEq(portfolio.totalSupply(), initialDepositAmount + lp2DepositAmount + lp3DepositAmount);

        // Verify ratios still maintained
        balance0 = token0.balanceOf(address(portfolio));
        balance1 = token1.balanceOf(address(portfolio));
        ratio = (balance1 * 1e18) / balance0;
        assertEq(ratio, 2e18);

        // Fourth deposit by lp1 again (same LP deposits twice)
        uint256 lp1SecondDepositAmount = 300 * 10**18;

        token0.transfer(lp1, lp1SecondDepositAmount);
        token1.transfer(lp1, lp1SecondDepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lp1SecondDepositAmount);
        token1.approve(address(portfolio), lp1SecondDepositAmount * 2);
        portfolio.deposit(lp1SecondDepositAmount);
        vm.stopPrank();

        // Verify final state
        assertEq(portfolio.balanceOf(lp1), initialDepositAmount + lp1SecondDepositAmount);
        assertEq(
            portfolio.totalSupply(),
            initialDepositAmount + lp2DepositAmount + lp3DepositAmount + lp1SecondDepositAmount
        );

        // Verify final ratios still maintained
        balance0 = token0.balanceOf(address(portfolio));
        balance1 = token1.balanceOf(address(portfolio));
        ratio = (balance1 * 1e18) / balance0;
        assertEq(ratio, 2e18);

        // Verify all LPs have correct LP token balances
        assertEq(portfolio.balanceOf(lp1), initialDepositAmount + lp1SecondDepositAmount);
        assertEq(portfolio.balanceOf(lp2), lp2DepositAmount);
        assertEq(portfolio.balanceOf(lp3), lp3DepositAmount);
    }

    // Phase 6: LP Withdraw tests
    function test_WithdrawBurnsLPTokensAndReturnsUnderlyingTokens() public {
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

        uint256 depositAmount = 1000 * 10**18;

        // LP1 deposits
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2);
        token2.transfer(lp1, depositAmount * 3);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        token2.approve(address(portfolio), depositAmount * 3);
        portfolio.deposit(depositAmount);

        // LP1 now has 1000 LP tokens
        assertEq(portfolio.balanceOf(lp1), depositAmount);
        assertEq(portfolio.totalSupply(), depositAmount);

        // LP1 withdraws 500 LP tokens (50%)
        uint256 withdrawAmount = 500 * 10**18;
        portfolio.withdraw(withdrawAmount);
        vm.stopPrank();

        // Verify LP tokens burned
        assertEq(portfolio.balanceOf(lp1), depositAmount - withdrawAmount);
        assertEq(portfolio.totalSupply(), depositAmount - withdrawAmount);

        // Verify LP received 50% of each underlying token
        // Portfolio had: 1000 token0, 2000 token1, 3000 token2
        // LP should receive: 500 token0, 1000 token1, 1500 token2
        assertEq(token0.balanceOf(lp1), 500 * 10**18);
        assertEq(token1.balanceOf(lp1), 1000 * 10**18);
        assertEq(token2.balanceOf(lp1), 1500 * 10**18);

        // Verify portfolio balances reduced correctly
        assertEq(token0.balanceOf(address(portfolio)), 500 * 10**18);
        assertEq(token1.balanceOf(address(portfolio)), 1000 * 10**18);
        assertEq(token2.balanceOf(address(portfolio)), 1500 * 10**18);
    }

    function test_WithdrawCalculationFormulaCorrect() public {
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

        // LP1 deposits 1000, gets 1000 LP
        uint256 lp1DepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lp1DepositAmount);
        token1.transfer(lp1, lp1DepositAmount * 2);
        token2.transfer(lp1, lp1DepositAmount * 3);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lp1DepositAmount);
        token1.approve(address(portfolio), lp1DepositAmount * 2);
        token2.approve(address(portfolio), lp1DepositAmount * 3);
        portfolio.deposit(lp1DepositAmount);
        vm.stopPrank();

        // LP2 deposits 500, gets 500 LP
        address lp2 = address(0x3);
        uint256 lp2DepositAmount = 500 * 10**18;
        token0.transfer(lp2, lp2DepositAmount);
        token1.transfer(lp2, lp2DepositAmount * 2);
        token2.transfer(lp2, lp2DepositAmount * 3);

        vm.startPrank(lp2);
        token0.approve(address(portfolio), lp2DepositAmount);
        token1.approve(address(portfolio), lp2DepositAmount * 2);
        token2.approve(address(portfolio), lp2DepositAmount * 3);
        portfolio.deposit(lp2DepositAmount);
        vm.stopPrank();

        // Total LP supply = 1500
        // Portfolio holds: 1500 token0, 3000 token1, 4500 token2
        assertEq(portfolio.totalSupply(), 1500 * 10**18);

        // LP1 withdraws 300 LP tokens
        uint256 withdrawAmount = 300 * 10**18;
        vm.prank(lp1);
        portfolio.withdraw(withdrawAmount);

        // Formula: tokenAmount = (lpAmount * balance) / totalSupply
        // For each token: (300 * 1500) / 1500 = 300
        assertEq(token0.balanceOf(lp1), 300 * 10**18);
        assertEq(token1.balanceOf(lp1), 600 * 10**18);
        assertEq(token2.balanceOf(lp1), 900 * 10**18);

        // Total supply should be 1200 now
        assertEq(portfolio.totalSupply(), 1200 * 10**18);

        // Portfolio should have 1200 of each token (proportionally)
        assertEq(token0.balanceOf(address(portfolio)), 1200 * 10**18);
        assertEq(token1.balanceOf(address(portfolio)), 2400 * 10**18);
        assertEq(token2.balanceOf(address(portfolio)), 3600 * 10**18);
    }

    function test_RevertIf_WithdrawMoreThanOwned() public {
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

        // LP1 deposits and gets 1000 LP tokens
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        portfolio.deposit(depositAmount);

        // Try to withdraw more than owned (1001 LP tokens)
        // OpenZeppelin v5+ uses custom errors instead of string messages
        vm.expectRevert();
        portfolio.withdraw(1001 * 10**18);
        vm.stopPrank();
    }

    function test_TokenRatiosPreservedAfterWithdraw() public {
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

        uint256 depositAmount = 1000 * 10**18;

        // LP1 deposits
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2);
        token2.transfer(lp1, depositAmount * 3);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        token2.approve(address(portfolio), depositAmount * 3);
        portfolio.deposit(depositAmount);

        // Record ratios before withdraw
        uint256 balance0Before = token0.balanceOf(address(portfolio));
        uint256 balance1Before = token1.balanceOf(address(portfolio));
        uint256 balance2Before = token2.balanceOf(address(portfolio));

        uint256 ratio1To0Before = (balance1Before * 1e18) / balance0Before;
        uint256 ratio2To0Before = (balance2Before * 1e18) / balance0Before;

        // LP1 withdraws 50% (500 LP tokens)
        portfolio.withdraw(500 * 10**18);
        vm.stopPrank();

        // Record ratios after withdraw
        uint256 balance0After = token0.balanceOf(address(portfolio));
        uint256 balance1After = token1.balanceOf(address(portfolio));
        uint256 balance2After = token2.balanceOf(address(portfolio));

        uint256 ratio1To0After = (balance1After * 1e18) / balance0After;
        uint256 ratio2To0After = (balance2After * 1e18) / balance0After;

        // CRITICAL INVARIANT: Ratios must remain exactly the same
        assertEq(ratio1To0After, ratio1To0Before);
        assertEq(ratio2To0After, ratio2To0Before);

        // Verify the actual ratio values match expected weights
        assertEq(ratio1To0After, 2e18); // 200/100 = 2
        assertEq(ratio2To0After, 3e18); // 300/100 = 3
    }

    function test_MultipleSequentialWithdrawals() public {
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

        // LP1 deposits 1000, gets 1000 LP
        uint256 lp1DepositAmount = 1000 * 10**18;
        token0.transfer(lp1, lp1DepositAmount);
        token1.transfer(lp1, lp1DepositAmount * 2);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), lp1DepositAmount);
        token1.approve(address(portfolio), lp1DepositAmount * 2);
        portfolio.deposit(lp1DepositAmount);
        vm.stopPrank();

        // LP2 deposits 500, gets 500 LP
        address lp2 = address(0x3);
        uint256 lp2DepositAmount = 500 * 10**18;
        token0.transfer(lp2, lp2DepositAmount);
        token1.transfer(lp2, lp2DepositAmount * 2);

        vm.startPrank(lp2);
        token0.approve(address(portfolio), lp2DepositAmount);
        token1.approve(address(portfolio), lp2DepositAmount * 2);
        portfolio.deposit(lp2DepositAmount);
        vm.stopPrank();

        // Total: 1500 LP, 1500 token0, 3000 token1

        // Withdrawal 1: LP1 withdraws 300 LP
        vm.prank(lp1);
        portfolio.withdraw(300 * 10**18);

        assertEq(portfolio.balanceOf(lp1), 700 * 10**18);
        assertEq(portfolio.totalSupply(), 1200 * 10**18);

        // Verify ratios preserved after first withdrawal
        uint256 balance0 = token0.balanceOf(address(portfolio));
        uint256 balance1 = token1.balanceOf(address(portfolio));
        assertEq((balance1 * 1e18) / balance0, 2e18);

        // Withdrawal 2: LP2 withdraws 200 LP
        vm.prank(lp2);
        portfolio.withdraw(200 * 10**18);

        assertEq(portfolio.balanceOf(lp2), 300 * 10**18);
        assertEq(portfolio.totalSupply(), 1000 * 10**18);

        // Verify ratios still preserved
        balance0 = token0.balanceOf(address(portfolio));
        balance1 = token1.balanceOf(address(portfolio));
        assertEq((balance1 * 1e18) / balance0, 2e18);

        // Withdrawal 3: LP1 withdraws remaining 700 LP
        vm.prank(lp1);
        portfolio.withdraw(700 * 10**18);

        assertEq(portfolio.balanceOf(lp1), 0);
        assertEq(portfolio.totalSupply(), 300 * 10**18);

        // Verify ratios STILL preserved
        balance0 = token0.balanceOf(address(portfolio));
        balance1 = token1.balanceOf(address(portfolio));
        assertEq((balance1 * 1e18) / balance0, 2e18);

        // Only LP2's 300 LP remain
        assertEq(portfolio.balanceOf(lp2), 300 * 10**18);
    }

    function test_WithdrawAllLPTokensDrainsPool() public {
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

        uint256 depositAmount = 1000 * 10**18;

        // LP1 deposits
        token0.transfer(lp1, depositAmount);
        token1.transfer(lp1, depositAmount * 2);
        token2.transfer(lp1, depositAmount * 3);

        vm.startPrank(lp1);
        token0.approve(address(portfolio), depositAmount);
        token1.approve(address(portfolio), depositAmount * 2);
        token2.approve(address(portfolio), depositAmount * 3);
        portfolio.deposit(depositAmount);

        // LP1 withdraws all 1000 LP tokens
        portfolio.withdraw(depositAmount);
        vm.stopPrank();

        // Verify LP has 0 LP tokens
        assertEq(portfolio.balanceOf(lp1), 0);
        assertEq(portfolio.totalSupply(), 0);

        // Verify portfolio balances are 0
        assertEq(token0.balanceOf(address(portfolio)), 0);
        assertEq(token1.balanceOf(address(portfolio)), 0);
        assertEq(token2.balanceOf(address(portfolio)), 0);

        // Verify LP received all tokens back
        assertEq(token0.balanceOf(lp1), depositAmount);
        assertEq(token1.balanceOf(lp1), depositAmount * 2);
        assertEq(token2.balanceOf(lp1), depositAmount * 3);

        // Test edge case: After complete drainage, another LP can do fresh initial deposit
        address lp3 = address(0x5);
        uint256 newDepositAmount = 500 * 10**18;

        token0.transfer(lp3, newDepositAmount);
        token1.transfer(lp3, newDepositAmount * 2);
        token2.transfer(lp3, newDepositAmount * 3);

        vm.startPrank(lp3);
        token0.approve(address(portfolio), newDepositAmount);
        token1.approve(address(portfolio), newDepositAmount * 2);
        token2.approve(address(portfolio), newDepositAmount * 3);
        portfolio.deposit(newDepositAmount);
        vm.stopPrank();

        // Verify fresh initial deposit works (totalSupply was 0, should use initial deposit logic)
        assertEq(portfolio.balanceOf(lp3), newDepositAmount);
        assertEq(portfolio.totalSupply(), newDepositAmount);
    }
}
