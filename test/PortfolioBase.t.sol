// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
import "../src/Portfolio.sol";
import "../src/MockERC20.sol";

abstract contract PortfolioBase is Test {
    Portfolio public portfolio;
    MockERC20 public stakingToken;
    MockERC20 public token0;
    MockERC20 public token1;
    MockERC20 public token2;

    address public manager = address(this);
    address public mm1 = address(0x1);
    address public lp1 = address(0x2);

    uint256 public constant SUBMIT_BID_DURATION = 1 hours;
    uint256 public constant REVEAL_BID_DURATION = 30 minutes;
    uint256 public constant REBALANCING_DURATION = 2 hours;
    uint256 public constant MINIMUM_STAKE = 1000 * 10**18;
    uint256 public constant TOLERANCE = 1e14; // 1 basis point

    function setUp() public {
        // Deploy tokens
        stakingToken = new MockERC20("Staking Token", "STK", 1000000 * 10**18);
        token0 = new MockERC20("Token 0", "TK0", 1000000 * 10**18);
        token1 = new MockERC20("Token 1", "TK1", 1000000 * 10**18);
        token2 = new MockERC20("Token 2", "TK2", 1000000 * 10**18);
    }
}
