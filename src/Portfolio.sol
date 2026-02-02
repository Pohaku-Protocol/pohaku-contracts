// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./MockERC20.sol";

/**
 * @title Portfolio
 * @notice A DeFi portfolio management contract that separates portfolio composition from trade execution
 * @dev Inherits ERC20 to issue LP tokens representing portfolio ownership shares.
 * Uses a state machine for auction-based rebalancing: IDLE → SUBMIT_BIDS → REVEAL_BIDS → REBALANCING → IDLE
 *
 * Key invariants:
 * - Token ratios must match weights after deposits, withdrawals, and rebalancing
 * - Market makers cannot withdraw stake during active auction participation
 * - Only the auction winner can execute rebalancing
 * - Failed rebalancing (timeout or wrong ratios) results in stake slashing
 */
contract Portfolio is ERC20 {
    /// @notice Auction state machine phases
    enum AuctionState {
        IDLE,           // No active auction
        SUBMIT_BIDS,    // Market makers submit sealed bids
        REVEAL_BIDS,    // Market makers reveal their bids
        REBALANCING     // Winner executes portfolio rebalancing
    }

    // Manager and configuration
    /// @notice Address authorized to propose portfolio rebalances (set at deployment)
    address public manager;

    /// @notice Token used for market maker staking and slashing
    address public stakingToken;

    /// @notice Duration of the sealed bid submission phase (seconds)
    uint256 public submitBidDuration;

    /// @notice Duration of the bid reveal phase (seconds)
    uint256 public revealBidDuration;

    /// @notice Duration the winner has to execute rebalancing before timeout (seconds)
    uint256 public rebalancingDuration;

    /// @notice Tolerance for ratio verification (e.g., 1e14 = 1 basis point = 0.01%)
    uint256 public tolerance;

    /// @notice Minimum stake required to participate in auctions
    uint256 public minimumStake;

    /// @notice Denominator for bid calculations (18 decimals)
    uint256 public constant BID_DENOMINATOR = 1e18;

    // Current portfolio state
    /// @notice Current portfolio token addresses
    address[] public tokens;

    /// @notice Current portfolio weights (ratios of token amounts, not values)
    uint256[] public weights;

    // Future portfolio state (during rebalancing)
    /// @notice Proposed token addresses (active during auction)
    address[] public futureTokens;

    /// @notice Proposed weights (active during auction)
    uint256[] public futureWeights;

    // Auction state
    /// @notice Current phase of the auction state machine
    AuctionState public auctionState;

    /// @notice Timestamp when current auction phase started
    uint256 public auctionStartTime;

    /// @notice Address of the winning market maker
    address public currentWinner;

    /// @notice Winning bid amount (percentage of LP supply with 18 decimals)
    uint256 public winningBid;

    /// @notice List of market makers participating in current auction
    address[] public currentAuctionBidders;

    // Market maker tracking
    /// @notice Amount staked by each market maker
    mapping(address => uint256) public stakes;

    /// @notice Whether market maker has active bid (blocks unstaking)
    mapping(address => bool) public hasActiveBid;

    /// @notice Sealed bid hashes submitted by market makers
    mapping(address => bytes32) public sealedBids;

    /// @notice Whether market maker has revealed their bid
    mapping(address => bool) public hasRevealed;

    /**
     * @notice Deploys the Portfolio contract with initial composition and configuration
     * @param name Name of the LP token
     * @param symbol Symbol of the LP token
     * @param initialTokens Array of token addresses for initial portfolio composition
     * @param initialWeights Array of weights defining token ratios (not values)
     * @param _stakingToken Token address used for market maker staking
     * @param _submitBidDuration Duration for sealed bid submission phase (seconds)
     * @param _revealBidDuration Duration for bid reveal phase (seconds)
     * @param _rebalancingDuration Duration winner has to complete rebalancing (seconds)
     * @param _tolerance Ratio verification tolerance (e.g., 1e14 = 1 basis point)
     * @param _minimumStake Minimum stake required for auction participation
     * @dev Sets msg.sender as manager. Validates arrays are non-empty, matching lengths, no duplicates, and weights > 0
     */
    constructor(
        string memory name,
        string memory symbol,
        address[] memory initialTokens,
        uint256[] memory initialWeights,
        address _stakingToken,
        uint256 _submitBidDuration,
        uint256 _revealBidDuration,
        uint256 _rebalancingDuration,
        uint256 _tolerance,
        uint256 _minimumStake
    ) ERC20(name, symbol) {
        // Validate arrays
        require(initialTokens.length > 0, "Arrays cannot be empty");
        require(initialTokens.length == initialWeights.length, "Array lengths must match");

        // Validate weights are non-zero
        for (uint256 i = 0; i < initialWeights.length; i++) {
            require(initialWeights[i] > 0, "Weight cannot be zero");
        }

        // Check for duplicate token addresses
        for (uint256 i = 0; i < initialTokens.length; i++) {
            for (uint256 j = i + 1; j < initialTokens.length; j++) {
                require(initialTokens[i] != initialTokens[j], "Duplicate token address");
            }
        }

        // Set manager
        manager = msg.sender;

        // Set configuration
        stakingToken = _stakingToken;
        submitBidDuration = _submitBidDuration;
        revealBidDuration = _revealBidDuration;
        rebalancingDuration = _rebalancingDuration;
        tolerance = _tolerance;
        minimumStake = _minimumStake;

        // Initialize portfolio state
        tokens = initialTokens;
        weights = initialWeights;

        // Initialize auction state
        auctionState = AuctionState.IDLE;
    }

    // View functions
    /// @notice Returns current portfolio token addresses
    /// @return Array of token addresses in current portfolio state
    function getTokens() external view returns (address[] memory) {
        return tokens;
    }

    /// @notice Returns current portfolio weights
    /// @return Array of weights defining token ratios in current portfolio state
    function getWeights() external view returns (uint256[] memory) {
        return weights;
    }

    /// @notice Returns proposed portfolio token addresses
    /// @return Array of token addresses in proposed future state (empty if no active auction)
    function getFutureTokens() external view returns (address[] memory) {
        return futureTokens;
    }

    /// @notice Returns proposed portfolio weights
    /// @return Array of weights in proposed future state (empty if no active auction)
    function getFutureWeights() external view returns (uint256[] memory) {
        return futureWeights;
    }

    /// @notice Returns list of market makers participating in current auction
    /// @return Array of addresses that submitted bids in current auction
    function getCurrentAuctionBidders() external view returns (address[] memory) {
        return currentAuctionBidders;
    }

    // Market maker staking functions
    /**
     * @notice Stake tokens to participate in auctions as a market maker
     * @param amount Amount of staking tokens to stake
     * @dev Transfers staking tokens from caller. Staked tokens can be slashed for auction violations
     */
    function stake(uint256 amount) external {
        IERC20(stakingToken).transferFrom(msg.sender, address(this), amount);
        stakes[msg.sender] += amount;
    }

    /**
     * @notice Unstake tokens (withdraw from staking balance)
     * @param amount Amount of staking tokens to unstake
     * @dev Cannot unstake while hasActiveBid is true (prevents withdrawal during auction participation)
     */
    function unstake(uint256 amount) external {
        require(stakes[msg.sender] >= amount, "Insufficient stake");
        require(!hasActiveBid[msg.sender], "Cannot unstake with active bid");

        stakes[msg.sender] -= amount;
        IERC20(stakingToken).transfer(msg.sender, amount);
    }

    // LP deposit/withdraw functions
    /**
     * @notice Deposit tokens to receive LP tokens representing portfolio ownership
     * @param amount Amount of the reference token (tokens[0]) to deposit
     * @dev First deposit: mints LP tokens 1:1 with amount. Subsequent deposits: mints proportional LP tokens
     * based on formula (amount * totalSupply) / balance(tokens[0]). Transfers all portfolio tokens in weight ratios.
     * Preserves token ratio invariant.
     */
    function deposit(uint256 amount) external {
        if (totalSupply() == 0) {
            // Initial deposit: mint LP tokens equal to amount
            // Calculate required amounts for all tokens based on weights
            for (uint256 i = 0; i < tokens.length; i++) {
                uint256 requiredAmount = (amount * weights[i]) / weights[0];
                IERC20(tokens[i]).transferFrom(msg.sender, address(this), requiredAmount);
            }

            // Mint LP tokens
            _mint(msg.sender, amount);
        } else {
            // Subsequent deposit: calculate LP tokens based on existing ratio
            // Formula: lpToMint = (amount * totalSupply) / balance(tokens[0])
            uint256 lpToMint = (amount * totalSupply()) / IERC20(tokens[0]).balanceOf(address(this));

            // Transfer all tokens from depositor based on weights
            for (uint256 i = 0; i < tokens.length; i++) {
                uint256 requiredAmount = (amount * weights[i]) / weights[0];
                IERC20(tokens[i]).transferFrom(msg.sender, address(this), requiredAmount);
            }

            // Mint LP tokens to depositor
            _mint(msg.sender, lpToMint);
        }
    }

    /**
     * @notice Withdraw LP tokens to receive proportional underlying tokens
     * @param lpAmount Amount of LP tokens to burn
     * @dev Burns LP tokens and transfers proportional amounts of all portfolio tokens based on formula
     * (lpAmount * balance) / totalSupply. Preserves token ratio invariant.
     */
    function withdraw(uint256 lpAmount) external {
        // Calculate and transfer proportional amounts of each token
        // Formula: tokenAmount = (lpAmount * balance) / totalSupply
        for (uint256 i = 0; i < tokens.length; i++) {
            uint256 tokenBalance = IERC20(tokens[i]).balanceOf(address(this));
            uint256 amountToReturn = (lpAmount * tokenBalance) / totalSupply();

            IERC20(tokens[i]).transfer(msg.sender, amountToReturn);
        }

        // Burn LP tokens (this will revert if balance insufficient)
        _burn(msg.sender, lpAmount);
    }

    // Manager proposes rebalance function
    /**
     * @notice Propose a new portfolio composition, initiating an auction for rebalancing
     * @param newTokens Array of token addresses for proposed portfolio
     * @param newWeights Array of weights for proposed portfolio
     * @dev Only manager can call. Must be in IDLE state. Validates arrays (non-empty, matching lengths,
     * no duplicates, weights > 0). Transitions to SUBMIT_BIDS state and starts auction timer.
     */
    function proposeRebalance(address[] memory newTokens, uint256[] memory newWeights) external {
        // Only manager can call
        require(msg.sender == manager, "Only manager can call");

        // Must be in IDLE state
        require(auctionState == AuctionState.IDLE, "Must be in IDLE state");

        // Validate arrays
        require(newTokens.length > 0, "Arrays cannot be empty");
        require(newTokens.length == newWeights.length, "Array lengths must match");

        // Validate weights are non-zero
        for (uint256 i = 0; i < newWeights.length; i++) {
            require(newWeights[i] > 0, "Weight cannot be zero");
        }

        // Check for duplicate token addresses
        for (uint256 i = 0; i < newTokens.length; i++) {
            for (uint256 j = i + 1; j < newTokens.length; j++) {
                require(newTokens[i] != newTokens[j], "Duplicate token address");
            }
        }

        // Set future state
        futureTokens = newTokens;
        futureWeights = newWeights;

        // Record auction start time
        auctionStartTime = block.timestamp;

        // Transition to SUBMIT_BIDS state
        auctionState = AuctionState.SUBMIT_BIDS;
    }

    // Market maker submits sealed bid
    /**
     * @notice Submit a sealed bid to participate in the auction
     * @param bidHash Hash of keccak256(abi.encodePacked(bidAmount, salt))
     * @dev Must be in SUBMIT_BIDS state. Requires stake >= minimumStake. Sets hasActiveBid flag
     * (blocks unstaking). Can overwrite previous bid before reveal phase.
     */
    function submitBid(bytes32 bidHash) external {
        // Must be in SUBMIT_BIDS state
        require(auctionState == AuctionState.SUBMIT_BIDS, "Must be in SUBMIT_BIDS state");

        // Require minimum stake
        require(stakes[msg.sender] >= minimumStake, "Insufficient stake");

        // Store sealed bid
        sealedBids[msg.sender] = bidHash;

        // Add to currentAuctionBidders if not already present
        if (!hasActiveBid[msg.sender]) {
            currentAuctionBidders.push(msg.sender);
        }

        // Set hasActiveBid flag
        hasActiveBid[msg.sender] = true;
    }

    // Advance from SUBMIT_BIDS to REVEAL_BIDS phase
    /**
     * @notice Advance auction from SUBMIT_BIDS to REVEAL_BIDS phase
     * @dev Permissionless - anyone can call after submitBidDuration elapses. If no bidders,
     * transitions to IDLE. Otherwise transitions to REVEAL_BIDS and resets auction timer.
     */
    function advanceFromSubmitBids() external {
        // Must be in SUBMIT_BIDS state
        require(auctionState == AuctionState.SUBMIT_BIDS, "Must be in SUBMIT_BIDS state");

        // Must wait for duration to elapse
        require(block.timestamp >= auctionStartTime + submitBidDuration, "Duration not elapsed");

        // If no bidders, transition back to IDLE
        if (currentAuctionBidders.length == 0) {
            _transitionToIdle();
        } else {
            // Transition to REVEAL_BIDS state
            auctionState = AuctionState.REVEAL_BIDS;
            auctionStartTime = block.timestamp;
        }
    }

    // Market maker reveals their bid
    /**
     * @notice Reveal a previously submitted sealed bid
     * @param bidAmount Bid amount (percentage of LP supply with 18 decimals, e.g., 5e17 = 50%)
     * @param salt Random salt used in bid hash
     * @dev Must be in REVEAL_BIDS state. Verifies hash matches sealed bid. Bid amount must be > 0.
     * Updates currentWinner if this is the lowest revealed bid. Lower bids = less LP token dilution.
     */
    function revealBid(uint256 bidAmount, bytes32 salt) external {
        // Must be in REVEAL_BIDS state
        require(auctionState == AuctionState.REVEAL_BIDS, "Must be in REVEAL_BIDS state");

        // Must have submitted a bid
        require(sealedBids[msg.sender] != bytes32(0), "Must have submitted bid");

        // Verify the reveal matches the sealed bid
        require(keccak256(abi.encodePacked(bidAmount, salt)) == sealedBids[msg.sender], "Invalid reveal");

        // Require bidAmount to be greater than zero
        /* Kenny says:
        If we do not make this check, then the market maker can submit a zero bid, then a second market maker
        can submit an arbitrarily high bid and become the winner. This is bad.
        Requiring the bidAmount to be greater than zero should fix this. 
        However, this is a messy solution. 
        For the prototype, we will go with this simple fix. Flagging this for future iterations.
        */
        require(bidAmount > 0, "Bid amount must be greater than zero");

        // Mark as revealed
        hasRevealed[msg.sender] = true;

        // Update winner if this is the lowest bid so far
        // First reveal (winningBid == 0) or lower bid than current winner
        if (winningBid == 0 || bidAmount < winningBid) { 
            /* Kenny says:
            There is a potential vulnerability here!
            A market maker can submit a zero bid. Then the winning bid will be zero.
            Then another market maker submits an arbitrarily high bid and will become the winner.
            To fix this, we should require that bidAmount is greater than zero.
            We have added this check above. Flagging this for future iterations.
             */
            winningBid = bidAmount;
            currentWinner = msg.sender;
        }
    }

    // Advance from REVEAL_BIDS to REBALANCING phase
    /**
     * @notice Advance auction from REVEAL_BIDS to REBALANCING phase
     * @dev Permissionless - anyone can call after revealBidDuration elapses. Slashes all non-revealing
     * bidders. If no winner (zero reveals), transitions to IDLE. Otherwise transitions to REBALANCING.
     */
    function advanceFromRevealBids() external {
        // Must be in REVEAL_BIDS state
        require(auctionState == AuctionState.REVEAL_BIDS, "Must be in REVEAL_BIDS state");

        // Must wait for duration to elapse
        require(block.timestamp >= auctionStartTime + revealBidDuration, "Duration not elapsed");

        // Winner exists - slash non-revealers and transition to REBALANCING
        for (uint256 i = 0; i < currentAuctionBidders.length; i++) {
            address bidder = currentAuctionBidders[i];
            if (!hasRevealed[bidder]) {
                _slash(bidder);
            }
        }

        if (currentWinner == address(0)) {
            // No winner - transition back to IDLE
            _transitionToIdle();
            return;
        }

        // Transition to REBALANCING state
        auctionState = AuctionState.REBALANCING;
        auctionStartTime = block.timestamp;
}

    /**
     * @dev Slash a market maker by burning their staked tokens
     * @param marketMaker Address of market maker to slash
     * Used for auction violations: failing to reveal bid or failing to complete rebalancing
     */
    function _slash(address marketMaker) internal {
        uint256 stakeAmount = stakes[marketMaker];
        stakes[marketMaker] = 0;

        // Burn the staked tokens - OpenZeppelin ERC20 blocks transfers to address(0)
        // so we use MockERC20's burn function instead
        MockERC20(stakingToken).burn(address(this), stakeAmount);
    }

    // Market maker adds tokens during rebalancing
    /**
     * @notice Execute portfolio rebalancing by adding tokens (winner only)
     * @param tokensAdded Array of token addresses (must match futureTokens exactly)
     * @param amounts Array of token amounts to add
     * @dev Only currentWinner can call. Must be in REBALANCING state. Transfers tokens from winner,
     * verifies ratios match futureWeights within tolerance. On success: mints LP reward, updates
     * portfolio state, transitions to IDLE. On failure: reverts (winner can retry).
     */
    function addTokens(address[] memory tokensAdded, uint256[] memory amounts) external {
        // Input validation
        require(auctionState == AuctionState.REBALANCING, "Must be in REBALANCING state");
        require(msg.sender == currentWinner, "Only winner can call");
        require(tokensAdded.length == amounts.length, "Array lengths must match");
        require(tokensAdded.length == futureTokens.length, "Must match future tokens length");

        // Verify tokensAdded matches futureTokens exactly
        for (uint256 i = 0; i < tokensAdded.length; i++) {
            require(tokensAdded[i] == futureTokens[i], "Token mismatch");
        }

        // Transfer tokens from market maker
        for (uint256 i = 0; i < tokensAdded.length; i++) {
            if (amounts[i] > 0) {
                IERC20(tokensAdded[i]).transferFrom(msg.sender, address(this), amounts[i]);
            }
        }

        // Verify ratios match futureWeights
        require(_verifyRatios(), "Ratio verification failed");

        // Calculate LP reward: (winningBid * totalSupply) / BID_DENOMINATOR
        uint256 lpReward = (winningBid * totalSupply()) / BID_DENOMINATOR;

        // Mint LP tokens to winner
        _mint(currentWinner, lpReward);

        // Update current state to match future state
        tokens = futureTokens;
        weights = futureWeights;

        // Clean up and transition to IDLE
        _transitionToIdle();
    }

    // Timeout mechanism for rebalancing phase
    /**
     * @notice Timeout the rebalancing phase if winner fails to complete in time
     * @dev Permissionless - anyone can call after rebalancingDuration elapses. Slashes winner's stake,
     * preserves current portfolio state (no composition change), transitions to IDLE.
     */
    function timeoutRebalancing() external {
        // Must be in REBALANCING state
        require(auctionState == AuctionState.REBALANCING, "Must be in REBALANCING state");

        // Must wait for duration to elapse
        require(block.timestamp >= auctionStartTime + rebalancingDuration, "Timeout not reached");

        // Slash the winner for failing to complete rebalancing
        _slash(currentWinner);

        // Clean up and transition to IDLE
        _transitionToIdle();
    }

    /**
     * @dev Verify portfolio token balances match futureWeights ratios within tolerance
     * @return true if all ratios valid, false otherwise
     * Uses token[0] as reference - checks balance[0]/weight[0] ≈ balance[i]/weight[i] for all i
     */
    function _verifyRatios() internal view returns (bool) {
        // Get reference token (token[0]) balance and weight
        uint256 balance0 = IERC20(futureTokens[0]).balanceOf(address(this));
        uint256 weight0 = futureWeights[0];

        // Check each token against the reference token
        for (uint256 i = 1; i < futureTokens.length; i++) {
            uint256 balanceI = IERC20(futureTokens[i]).balanceOf(address(this));
            uint256 weightI = futureWeights[i];

            // Expected ratio: balance0 / weight0 == balanceI / weightI
            // Rearranged to avoid division: balance0 * weightI == balanceI * weight0
            uint256 actualRatio = balance0 * weightI;
            uint256 expectedRatio = balanceI * weight0;

            // Calculate absolute difference
            uint256 diff;
            if (actualRatio > expectedRatio) {
                diff = actualRatio - expectedRatio;
            } else {
                diff = expectedRatio - actualRatio;
            }

            // Check: diff / expectedRatio < tolerance / 1e18
            // Rearranged to avoid division: diff * 1e18 < expectedRatio * tolerance
            if (diff * 1e18 >= expectedRatio * tolerance) {
                return false;
            }
        }

        return true;
    }

    /**
     * @dev Clean up auction state and transition to IDLE
     * Clears bidder flags, sealed bids, reveal tracking, future state arrays, and winner tracking.
     * Allows all bidders to unstake after auction completes.
     */
    function _transitionToIdle() internal {
        // Clear bidder flags before deleting array
        for (uint256 i = 0; i < currentAuctionBidders.length; i++) {
            address bidder = currentAuctionBidders[i];
            hasActiveBid[bidder] = false;
            delete sealedBids[bidder];
            delete hasRevealed[bidder];
        }

        // Clean up future state arrays
        delete futureTokens;
        delete futureWeights;

        // Clean up auction bidders array
        delete currentAuctionBidders;

        // Reset winner tracking
        currentWinner = address(0);
        winningBid = 0;

        // Transition to IDLE
        auctionState = AuctionState.IDLE;
    }
}