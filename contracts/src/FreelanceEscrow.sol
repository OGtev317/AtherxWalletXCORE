// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title FreelanceEscrow
/// @notice Simple milestone escrow for freelancers on Athera.
contract FreelanceEscrow {
    using SafeERC20 for IERC20;

    struct Milestone {
        address freelancer;
        address client;
        address token;
        uint256 amount;
        uint64 dueDate;
        uint64 gracePeriod;
        string metadataURI;
        bool funded;
        bool releaseApproved;
        bool claimed;
    }

    uint256 public nextMilestoneID = 1;
    mapping(uint256 => Milestone) public milestones;

    event MilestoneCreated(
        uint256 indexed milestoneID,
        address indexed freelancer,
        address indexed client,
        address token,
        uint256 amount,
        uint64 dueDate,
        string metadataURI
    );
    event MilestoneFunded(uint256 indexed milestoneID, address indexed client);
    event MilestoneReleaseApproved(uint256 indexed milestoneID, address indexed client);
    event MilestoneClaimed(uint256 indexed milestoneID, address indexed freelancer);

    error InvalidAddress();
    error InvalidAmount();
    error InvalidDate();
    error Unauthorized();
    error InvalidState();

    function createMilestone(
        address client,
        address token,
        uint256 amount,
        uint64 dueDate,
        string calldata metadataURI
    ) external returns (uint256 milestoneID) {
        if (client == address(0) || token == address(0)) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();
        if (dueDate <= block.timestamp) revert InvalidDate();

        milestoneID = nextMilestoneID++;
        milestones[milestoneID] = Milestone({
            freelancer: msg.sender,
            client: client,
            token: token,
            amount: amount,
            dueDate: dueDate,
            gracePeriod: 1 days,
            metadataURI: metadataURI,
            funded: false,
            releaseApproved: false,
            claimed: false
        });

        emit MilestoneCreated(milestoneID, msg.sender, client, token, amount, dueDate, metadataURI);
    }

    function fundMilestone(uint256 milestoneID) external {
        Milestone storage m = milestones[milestoneID];
        if (m.client == address(0)) revert InvalidState();
        if (msg.sender != m.client) revert Unauthorized();
        if (m.funded) revert InvalidState();

        IERC20(m.token).safeTransferFrom(msg.sender, address(this), m.amount);
        m.funded = true;
        emit MilestoneFunded(milestoneID, msg.sender);
    }

    function approveRelease(uint256 milestoneID) external {
        Milestone storage m = milestones[milestoneID];
        if (m.client == address(0)) revert InvalidState();
        if (msg.sender != m.client) revert Unauthorized();
        if (!m.funded || m.claimed) revert InvalidState();

        m.releaseApproved = true;
        emit MilestoneReleaseApproved(milestoneID, msg.sender);
    }

    function autoRelease(uint256 milestoneID) external {
        Milestone storage m = milestones[milestoneID];
        if (m.client == address(0)) revert InvalidState();
        if (!m.funded || m.claimed) revert InvalidState();
        if (block.timestamp < uint256(m.dueDate) + uint256(m.gracePeriod)) revert InvalidDate();

        m.releaseApproved = true;
    }

    function claim(uint256 milestoneID) external {
        Milestone storage m = milestones[milestoneID];
        if (m.client == address(0)) revert InvalidState();
        if (msg.sender != m.freelancer) revert Unauthorized();
        if (!m.funded || !m.releaseApproved || m.claimed) revert InvalidState();

        m.claimed = true;
        IERC20(m.token).safeTransfer(m.freelancer, m.amount);
        emit MilestoneClaimed(milestoneID, msg.sender);
    }
}
