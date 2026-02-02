// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/**
 * @title MockERC20
 * @notice Simple ERC20 token with public burn function for testing and staking
 * @dev Used as staking token in Portfolio contract. Public burn function enables slashing mechanism.
 */
contract MockERC20 is ERC20 {
    /**
     * @notice Deploy MockERC20 and mint initial supply to deployer
     * @param name Token name
     * @param symbol Token symbol
     * @param initialSupply Initial token supply minted to msg.sender
     */
    constructor(
        string memory name,
        string memory symbol,
        uint256 initialSupply
    ) ERC20(name, symbol) {
        _mint(msg.sender, initialSupply);
    }

    /**
     * @notice Burn tokens from specified address
     * @param from Address to burn tokens from
     * @param amount Amount of tokens to burn
     * @dev Permissionless - anyone can call. Used by Portfolio contract to slash stakes.
     */
    function burn(address from, uint256 amount) public {
        _burn(from, amount);
    }
}
