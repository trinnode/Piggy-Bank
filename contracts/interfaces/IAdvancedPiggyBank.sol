// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title IAdvancedPiggyBank
 * @dev Interface for the AdvancedPiggyBank contract
 */
interface IAdvancedPiggyBank {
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
        uint256 penaltyRate;
        bool autoCompound;
    }

    struct Milestone {
        uint256 targetAmount;
        uint256 rewardAmount;
        bool reached;
    }

    // Events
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

    // Functions
    function createSavingsPlan(
        address _token,
        uint256 _targetAmount,
        uint256 _lockPeriod,
        uint256 _milestoneCount,
        bool _autoCompound
    ) external returns (uint256);

    function deposit(uint256 _planId, uint256 _amount) external payable;
    function withdraw(uint256 _planId, uint256 _amount) external;
    
    // View functions
    function getUserPlans(address _user) external view returns (uint256[] memory);
    function getPlanDetails(uint256 _planId) external view returns (SavingsPlan memory);
    function getMilestones(uint256 _planId) external view returns (Milestone[] memory);
    function getPlanProgress(uint256 _planId) external view returns (uint256 progress, uint256 timeRemaining);
}
