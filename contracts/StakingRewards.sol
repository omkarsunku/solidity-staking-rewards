// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title StakingRewards
/// @author Omkar Sai Sunku
/// @notice Stake an ERC-20 token and earn a second ERC-20 as rewards, streamed linearly over time.
/// @dev Implements the battle-tested Synthetix "rewardPerToken" accumulator. Reward accounting is
///      O(1) per user no matter how many stakers exist: a single global accumulator advances with
///      time, and each user's share is settled lazily whenever they interact.
contract StakingRewards is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    /// @notice Token users stake.
    IERC20 public immutable stakingToken;
    /// @notice Token paid out as rewards.
    IERC20 public immutable rewardsToken;

    /// @notice Reward tokens emitted per second, shared across all stakers.
    uint256 public rewardRate;
    /// @notice Timestamp the global accumulator was last advanced.
    uint256 public lastUpdateTime;
    /// @notice Global accumulated reward-per-staked-token, scaled by 1e18.
    uint256 public rewardPerTokenStored;

    /// @notice Reward-per-token already credited to each user.
    mapping(address => uint256) public userRewardPerTokenPaid;
    /// @notice Rewards settled but not yet claimed, per user.
    mapping(address => uint256) public rewards;

    /// @notice Total tokens currently staked.
    uint256 public totalStaked;
    /// @notice Staked balance per user.
    mapping(address => uint256) public balanceOf;

    event Staked(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event RewardPaid(address indexed user, uint256 reward);
    event RewardRateUpdated(uint256 newRate);

    error ZeroAmount();
    error InsufficientStake();

    constructor(address _stakingToken, address _rewardsToken, address initialOwner)
        Ownable(initialOwner)
    {
        stakingToken = IERC20(_stakingToken);
        rewardsToken = IERC20(_rewardsToken);
    }

    /// @notice Current global reward-per-token, including time elapsed since the last update.
    function rewardPerToken() public view returns (uint256) {
        if (totalStaked == 0) {
            return rewardPerTokenStored;
        }
        return rewardPerTokenStored
            + ((block.timestamp - lastUpdateTime) * rewardRate * 1e18) / totalStaked;
    }

    /// @notice Total rewards earned by `account` (settled + still-accruing).
    function earned(address account) public view returns (uint256) {
        return (balanceOf[account] * (rewardPerToken() - userRewardPerTokenPaid[account])) / 1e18
            + rewards[account];
    }

    /// @dev Settles global + per-user reward accounting before any state change.
    modifier updateReward(address account) {
        rewardPerTokenStored = rewardPerToken();
        lastUpdateTime = block.timestamp;
        if (account != address(0)) {
            rewards[account] = earned(account);
            userRewardPerTokenPaid[account] = rewardPerTokenStored;
        }
        _;
    }

    /// @notice Stake `amount` of `stakingToken`. Caller must approve first.
    function stake(uint256 amount) external nonReentrant updateReward(msg.sender) {
        if (amount == 0) revert ZeroAmount();
        totalStaked += amount;
        balanceOf[msg.sender] += amount;
        stakingToken.safeTransferFrom(msg.sender, address(this), amount);
        emit Staked(msg.sender, amount);
    }

    /// @notice Withdraw `amount` of staked tokens. Accrued rewards remain claimable.
    function withdraw(uint256 amount) external nonReentrant updateReward(msg.sender) {
        if (amount == 0) revert ZeroAmount();
        if (balanceOf[msg.sender] < amount) revert InsufficientStake();
        totalStaked -= amount;
        balanceOf[msg.sender] -= amount;
        stakingToken.safeTransfer(msg.sender, amount);
        emit Withdrawn(msg.sender, amount);
    }

    /// @notice Claim all accrued rewards.
    function getReward() external nonReentrant updateReward(msg.sender) {
        uint256 reward = rewards[msg.sender];
        if (reward > 0) {
            rewards[msg.sender] = 0; // effects before interaction (CEI)
            rewardsToken.safeTransfer(msg.sender, reward);
            emit RewardPaid(msg.sender, reward);
        }
    }

    /// @notice Owner sets the per-second reward rate.
    /// @dev Settles global accrual at the OLD rate first, then applies the new rate.
    ///      Owner is responsible for funding this contract with enough `rewardsToken`.
    function setRewardRate(uint256 _rewardRate) external onlyOwner updateReward(address(0)) {
        rewardRate = _rewardRate;
        emit RewardRateUpdated(_rewardRate);
    }
}
