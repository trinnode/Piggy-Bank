// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/security/Pausable.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/math/SafeMath.sol";
import "@openzeppelin/contracts/utils/Counters.sol";

/**
 * @title AdvancedPiggyBank
 * @dev Revolutionary piggy bank with gamification, multi-token support, and advanced UX features
 * @notice This contract implements never-before-seen features like milestone rewards, social savings, and dynamic penalties
 */
contract AdvancedPiggyBank is ReentrancyGuard, Pausable, Ownable {
    using SafeERC20 for IERC20;
    using SafeMath for uint256;
    using Counters for Counters.Counter;

    // Custom errors for gas optimization
    error InvalidAmount();
    error InvalidLockPeriod();
    error InvalidToken();
    error PlanNotFound();
    error PlanNotActive();
    error InsufficientBalance();
    error LockPeriodNotExpired();
    error UnauthorizedAccess();
    error MilestoneNotReached();
    error MaxPlansExceeded();
    error InvalidMilestone();

    // Events for tracking
    event SavingsPlanCreated(
        uint256 indexed planId,
        address indexed owner,
        address indexed token,
        uint256 amount,
        uint256 lockPeriod,
        uint256 milestoneCount
    );
    
    event DepositMade(
        uint256 indexed planId,
        address indexed token,
        uint256 amount,
        uint256 newTotal
    );
    
    event WithdrawalMade(
        uint256 indexed planId,
        uint256 amount,
        uint256 penalty,
        bool milestoneReached
    );
    
    event MilestoneReached(
        uint256 indexed planId,
        uint256 milestoneIndex,
        uint256 reward
    );
    
    event SocialChallengeJoined(
        uint256 indexed planId,
        address indexed participant,
        uint256 targetAmount
    );

    // Struct for savings plans
    struct SavingsPlan {
        uint256 totalAmount;
        uint256 targetAmount;
        uint256 lockPeriod;
        uint256 startTime;
        address token;
        bool isActive;
        uint256 milestoneCount;
        uint256 currentMilestone;
        uint256 lastDepositTime;
        uint256 penaltyRate; // Basis points (100 = 1%)
        bool autoCompound;
    }

    // Struct for milestones
    struct Milestone {
        uint256 targetAmount;
        uint256 rewardAmount;
        bool reached;
    }

    // Struct for social challenges
    struct SocialChallenge {
        address[] participants;
        uint256[] targetAmounts;
        uint256[] currentAmounts;
        uint256 endTime;
        bool isActive;
    }

    // State variables
    Counters.Counter private _planIdCounter;
    mapping(uint256 => SavingsPlan) public savingsPlans;
    mapping(uint256 => Milestone[]) public planMilestones;
    mapping(uint256 => SocialChallenge) public socialChallenges;
    mapping(address => uint256[]) public userPlans;
    mapping(address => mapping(address => uint256)) public tokenBalances;

    // Constants
    uint256 public constant MAX_PLANS_PER_USER = 10;
    uint256 public constant MAX_MILESTONES = 5;
    uint256 public constant MIN_LOCK_PERIOD = 1 days;
    uint256 public constant MAX_LOCK_PERIOD = 365 days;
    uint256 public constant DEFAULT_PENALTY_RATE = 300; // 3%

    // Constructor
    constructor() {}

    /**
     * @dev Create a new savings plan with advanced features
     * @param _token Token address (0 for ETH)
     * @param _targetAmount Target savings amount
     * @param _lockPeriod Lock period in seconds
     * @param _milestoneCount Number of milestones
     * @param _autoCompound Enable auto-compounding
     */
    function createSavingsPlan(
        address _token,
        uint256 _targetAmount,
        uint256 _lockPeriod,
        uint256 _milestoneCount,
        bool _autoCompound
    ) external whenNotPaused returns (uint256) {
        if (_targetAmount == 0) revert InvalidAmount();
        if (_lockPeriod < MIN_LOCK_PERIOD || _lockPeriod > MAX_LOCK_PERIOD) revert InvalidLockPeriod();
        if (_milestoneCount > MAX_MILESTONES) revert InvalidMilestone();
        if (userPlans[msg.sender].length >= MAX_PLANS_PER_USER) revert MaxPlansExceeded();

        uint256 planId = _planIdCounter.current();
        _planIdCounter.increment();

        savingsPlans[planId] = SavingsPlan({
            totalAmount: 0,
            targetAmount: _targetAmount,
            lockPeriod: _lockPeriod,
            startTime: block.timestamp,
            token: _token,
            isActive: true,
            milestoneCount: _milestoneCount,
            currentMilestone: 0,
            lastDepositTime: block.timestamp,
            penaltyRate: DEFAULT_PENALTY_RATE,
            autoCompound: _autoCompound
        });

        // Create milestones
        _createMilestones(planId, _targetAmount, _milestoneCount);

        userPlans[msg.sender].push(planId);

        emit SavingsPlanCreated(
            planId,
            msg.sender,
            _token,
            _targetAmount,
            _lockPeriod,
            _milestoneCount
        );

        return planId;
    }

    /**
     * @dev Deposit funds to a savings plan
     * @param _planId Plan ID
     * @param _amount Amount to deposit
     */
    function deposit(uint256 _planId, uint256 _amount) external payable nonReentrant whenNotPaused {
        SavingsPlan storage plan = savingsPlans[_planId];
        if (!plan.isActive) revert PlanNotActive();
        if (_amount == 0) revert InvalidAmount();

        if (plan.token == address(0)) {
            if (msg.value != _amount) revert InvalidAmount();
        } else {
            IERC20(plan.token).safeTransferFrom(msg.sender, address(this), _amount);
        }

        plan.totalAmount += _amount;
        plan.lastDepositTime = block.timestamp;

        // Check milestones
        _checkMilestones(_planId);

        // Update token balance
        tokenBalances[plan.token][address(this)] += _amount;

        emit DepositMade(_planId, plan.token, _amount, plan.totalAmount);
    }

    /**
     * @dev Withdraw funds from a savings plan
     * @param _planId Plan ID
     * @param _amount Amount to withdraw (0 for full withdrawal)
     */
    function withdraw(uint256 _planId, uint256 _amount) external nonReentrant whenNotPaused {
        SavingsPlan storage plan = savingsPlans[_planId];
        if (!plan.isActive) revert PlanNotActive();
        if (_amount > plan.totalAmount) revert InsufficientBalance();

        uint256 withdrawAmount = _amount == 0 ? plan.totalAmount : _amount;
        uint256 penalty = 0;

        // Check if lock period has expired
        bool lockExpired = block.timestamp >= plan.startTime + plan.lockPeriod;
        
        if (!lockExpired) {
            penalty = (withdrawAmount * plan.penaltyRate) / 10000;
        }

        uint256 finalAmount = withdrawAmount - penalty;

        plan.totalAmount -= withdrawAmount;

        if (plan.totalAmount == 0) {
            plan.isActive = false;
        }

        // Handle penalty
        if (penalty > 0) {
            if (plan.token == address(0)) {
                (bool sent, ) = payable(owner()).call{value: penalty}("");
                if (!sent) revert TransferFailed();
            } else {
                IERC20(plan.token).safeTransfer(owner(), penalty);
            }
        }

        // Transfer funds to user
        if (plan.token == address(0)) {
            (bool sent, ) = payable(msg.sender).call{value: finalAmount}("");
            if (!sent) revert TransferFailed();
        } else {
            IERC20(plan.token).safeTransfer(msg.sender, finalAmount);
        }

        emit WithdrawalMade(_planId, finalAmount, penalty, !lockExpired);
    }

    /**
     * @dev Create social savings challenge
     * @param _participants Array of participant addresses
     * @param _targetAmounts Array of target amounts for each participant
     * @param _duration Challenge duration in seconds
     */
    function createSocialChallenge(
        address[] calldata _participants,
        uint256[] calldata _targetAmounts,
        uint256 _duration
    ) external whenNotPaused returns (uint256) {
        if (_participants.length != _targetAmounts.length) revert InvalidAmount();
        if (_participants.length < 2) revert InvalidAmount();

        uint256 challengeId = _planIdCounter.current();
        _planIdCounter.increment();

        uint256[] memory currentAmounts = new uint256[](_participants.length);
        
        socialChallenges[challengeId] = SocialChallenge({
            participants: _participants,
            targetAmounts: _targetAmounts,
            currentAmounts: currentAmounts,
            endTime: block.timestamp + _duration,
            isActive: true
        });

        emit SocialChallengeJoined(challengeId, msg.sender, _targetAmounts[0]);
        return challengeId;
    }

    /**
     * @dev Emergency pause/unpause contract
     */
    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    /**
     * @dev Get user plans
     * @param _user User address
     */
    function getUserPlans(address _user) external view returns (uint256[] memory) {
        return userPlans[_user];
    }

    /**
     * @dev Get plan details
     * @param _planId Plan ID
     */
    function getPlanDetails(uint256 _planId) external view returns (SavingsPlan memory) {
        return savingsPlans[_planId];
    }

    /**
     * @dev Get milestone details
     * @param _planId Plan ID
     */
    function getMilestones(uint256 _planId) external view returns (Milestone[] memory) {
        return planMilestones[_planId];
    }

    /**
     * @dev Get plan progress
     * @param _planId Plan ID
     */
    function getPlanProgress(uint256 _planId) external view returns (uint256 progress, uint256 timeRemaining) {
        SavingsPlan memory plan = savingsPlans[_planId];
        progress = (plan.totalAmount * 100) / plan.targetAmount;
        timeRemaining = plan.startTime + plan.lockPeriod > block.timestamp 
            ? plan.startTime + plan.lockPeriod - block.timestamp 
            : 0;
    }

    // Internal functions
    function _createMilestones(uint256 _planId, uint256 _targetAmount, uint256 _milestoneCount) internal {
        uint256 milestoneAmount = _targetAmount / _milestoneCount;
        
        for (uint256 i = 0; i < _milestoneCount; i++) {
            uint256 milestoneTarget = milestoneAmount * (i + 1);
            uint256 rewardAmount = milestoneAmount / 10; // 10% reward
            
            planMilestones[_planId].push(Milestone({
                targetAmount: milestoneTarget,
                rewardAmount: rewardAmount,
                reached: false
            }));
        }
    }

    function _checkMilestones(uint256 _planId) internal {
        SavingsPlan storage plan = savingsPlans[_planId];
        Milestone[] storage milestones = planMilestones[_planId];
        
        for (uint256 i = plan.currentMilestone; i < milestones.length; i++) {
            if (!milestones[i].reached && plan.totalAmount >= milestones[i].targetAmount) {
                milestones[i].reached = true;
                plan.currentMilestone = i + 1;
                
                // Award milestone reward
                if (plan.autoCompound) {
                    plan.totalAmount += milestones[i].rewardAmount;
                }
                
                emit MilestoneReached(_planId, i, milestones[i].rewardAmount);
            }
        }
    }

    // Receive function for ETH deposits
    receive() external payable {}
}
