// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
import "../src/MockERC20.sol";

contract MockERC20Test is Test {
    MockERC20 public token;
    address public deployer = address(this);
    uint256 public constant INITIAL_SUPPLY = 1000000 * 10**18;

    function setUp() public {
        token = new MockERC20("Mock Token", "MTK", INITIAL_SUPPLY);
    }

    function test_ConstructorMintsInitialSupply() public {
        assertEq(token.balanceOf(deployer), INITIAL_SUPPLY);
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
    }

    function test_HasCorrectNameSymbolDecimals() public {
        assertEq(token.name(), "Mock Token");
        assertEq(token.symbol(), "MTK");
        assertEq(token.decimals(), 18);
    }

    function test_BurnReducesBalanceAndTotalSupply() public {
        uint256 burnAmount = 100 * 10**18;
        uint256 initialBalance = token.balanceOf(deployer);
        uint256 initialTotalSupply = token.totalSupply();

        token.burn(deployer, burnAmount);

        assertEq(token.balanceOf(deployer), initialBalance - burnAmount);
        assertEq(token.totalSupply(), initialTotalSupply - burnAmount);
    }

    function test_BurnCanBeCalledPermissionlessly() public {
        address randomCaller = address(0x123);
        uint256 burnAmount = 50 * 10**18;

        vm.prank(randomCaller);
        token.burn(deployer, burnAmount);

        assertEq(token.balanceOf(deployer), INITIAL_SUPPLY - burnAmount);
    }
}
