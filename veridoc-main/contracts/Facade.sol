// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./Registry.sol";
import "./KeyManager.sol";
import "./Verifier.sol";

/**
 * @title VeriDocFacade
 * @dev Single entry point for all VeriDoc operations
 * Simplifies frontend interaction by combining all contracts
 */
contract VeriDocFacade {
    
    VeriDocRegistry public immutable registry;
    VeriDocKeyManager public immutable keyManager;
    VeriDocVerifier public immutable verifier;
    
    // Simplified structure for document creation
    struct CreateDocumentParams {
        bytes32 documentHash;           // Keccak256 hash of document
        bool isPublic;                 // Public or private
        uint32 expiresAt;             // Expiration time (0 = no limit)
        address[] signers;            // Signers
        string[] encryptedKeys;       // Encrypted keys for signers
        address[] accessUsers;        // Additional users with access (for private docs)
    }
    
    // Structure for full signing workflow
    struct SignDocumentParams {
        uint256 documentId;           // Document ID
        string signatureBase64;       // MetaMask signature in base64
        string encryptedKey;         // Encrypted key for synchronization
        bytes32 keyHash;            // Key hash
    }
    
    // Aggregated document information
    struct DocumentFullInfo {
        VeriDocRegistry.Document document;              // Basic information
        VeriDocVerifier.VerificationResult verification; // Verification result
        address[] signers;                              // Signers
        uint16 synchronizedKeysCount;                   // Number of synchronized keys
        bool isFullyComplete;                          // Fully completed
    }
    
    // Facade events
    event DocumentWorkflowStarted(
        uint256 indexed documentId,
        address indexed owner,
        uint16 requiredSignatures
    );
    
    event DocumentWorkflowCompleted(
        uint256 indexed documentId,
        uint16 totalSignatures,
        uint16 synchronizedKeys
    );
    
    constructor(
        address _registry,
        address _keyManager,
        address _verifier
    ) {
        require(_registry != address(0), "Invalid registry address");
        require(_keyManager != address(0), "Invalid key manager address");
        require(_verifier != address(0), "Invalid verifier address");
        
        registry = VeriDocRegistry(_registry);
        keyManager = VeriDocKeyManager(_keyManager);
        verifier = VeriDocVerifier(_verifier);
    }
    
    /**
     * @dev Creates document with full configuration (single transaction)
     * @param params Document creation parameters
     * @return documentId ID of created document
     */
    function createDocument(
        CreateDocumentParams calldata params
    ) external returns (uint256 documentId) {
        // Create document in main contract
        documentId = registry.createDocument(
            params.documentHash,
            params.isPublic,
            params.expiresAt,
            params.signers,
            params.encryptedKeys,
            params.accessUsers
        );
        
        emit DocumentWorkflowStarted(documentId, msg.sender, uint16(params.signers.length));
        
        return documentId;
    }
    
    /**
     * @dev Full document signing workflow (signature + key synchronization)
     * @param params Signing parameters
     */
    function signAndSynchronize(
        SignDocumentParams calldata params
    ) external {
        // 1. Sign document
        registry.signDocument(params.documentId, params.signatureBase64);
        
        // 2. Synchronize key
        keyManager.synchronizeKey(
            params.documentId,
            params.encryptedKey,
            params.keyHash
        );
        
        // 3. Check workflow completion
        if (keyManager.isDocumentFullyComplete(params.documentId)) {
            (,uint16 totalSignatures) = registry.getDocumentInfo(params.documentId);
            (,uint16 synchronizedKeys,) = keyManager.getSynchronizationStatus(params.documentId);
            
            emit DocumentWorkflowCompleted(params.documentId, totalSignatures, synchronizedKeys);
        }
    }
    
    /**
     * @dev Gets full document information
     * @param documentId Document ID
     * @return info Aggregated information
     */
    function getDocumentFullInfo(
        uint256 documentId
    ) external view returns (DocumentFullInfo memory info) {
        // Get basic information
        (VeriDocRegistry.Document memory doc, uint16 signaturesCount) = registry.getDocumentInfo(documentId);
        
        // Get verification result
        VeriDocVerifier.VerificationResult memory verification = verifier.verifyDocument(doc.documentHash);
        
        // Get signers
        (address[] memory signers,,) = registry.getDocumentSignatures(documentId);
        
        // Get synchronization information
        (,uint16 synchronizedKeysCount, bool isFullyComplete) = keyManager.getSynchronizationStatus(documentId);
        
        info = DocumentFullInfo({
            document: doc,
            verification: verification,
            signers: signers,
            synchronizedKeysCount: synchronizedKeysCount,
            isFullyComplete: isFullyComplete
        });
    }
    
    /**
     * @dev Gets user dashboard (aggregated information)
     * @param user User address
     * @return ownedDocs Owned documents
     * @return pendingDocs Documents awaiting signature
     * @return completedDocs Completed documents
     */
    function getUserDashboard(
        address user
    ) external view returns (
        uint256[] memory ownedDocs,
        uint256[] memory pendingDocs,
        uint256[] memory completedDocs
    ) {
        (uint256[] memory owned, uint256[] memory invited) = registry.getUserDocuments(user);
        
        // Filter documents by status
        uint256[] memory tempPending = new uint256[](invited.length);
        uint256[] memory tempCompleted = new uint256[](owned.length + invited.length);
        
        uint256 pendingCount = 0;
        uint256 completedCount = 0;
        
        // Check invited documents (awaiting signature)
        for (uint256 i = 0; i < invited.length; i++) {
            uint256 docId = invited[i];
            bool hasSigned = registry.hasSignedDocument(docId, user);
            (VeriDocRegistry.Document memory doc,) = registry.getDocumentInfo(docId);
            
            if (!hasSigned && !doc.isCompleted) {
                tempPending[pendingCount] = docId;
                pendingCount++;
            } else if (doc.isCompleted) {
                tempCompleted[completedCount] = docId;
                completedCount++;
            }
        }
        
        // Check owned documents (completed)
        for (uint256 i = 0; i < owned.length; i++) {
            uint256 docId = owned[i];
            (VeriDocRegistry.Document memory doc,) = registry.getDocumentInfo(docId);
            
            if (doc.isCompleted) {
                tempCompleted[completedCount] = docId;
                completedCount++;
            }
        }
        
        // Trim arrays to needed size
        ownedDocs = owned;
        pendingDocs = new uint256[](pendingCount);
        completedDocs = new uint256[](completedCount);
        
        for (uint256 i = 0; i < pendingCount; i++) {
            pendingDocs[i] = tempPending[i];
        }
        
        for (uint256 i = 0; i < completedCount; i++) {
            completedDocs[i] = tempCompleted[i];
        }
    }
    
    /**
     * @dev Quick document verification by hash (for QR codes)
     * @param documentHash Document hash
     * @return isValid Is document valid
     * @return isCompleted Is document completed
     * @return owner Document owner
     * @return signers List of signers
     */
    function quickVerify(
        bytes32 documentHash
    ) external view returns (
        bool isValid,
        bool isCompleted,
        address owner,
        address[] memory signers
    ) {
        (bool exists, bool completed, address docOwner, uint16 currentSigs, uint16 requiredSigs) = 
            registry.verifyDocumentByHash(documentHash);
        
        if (!exists) {
            return (false, false, address(0), signers);
        }
        
        uint256 documentId = registry.hashToDocumentId(documentHash);
        (VeriDocRegistry.Document memory doc,) = registry.getDocumentInfo(documentId);
        
        // Check expiration
        isValid = (doc.expiresAt == 0 || doc.expiresAt > block.timestamp);
        isCompleted = completed;
        owner = docOwner;
        
        if (currentSigs > 0) {
            (address[] memory docSigners,,) = registry.getDocumentSignatures(documentId);
            signers = docSigners;
        }
    }
    
    /**
     * @dev Batch operation: create multiple documents
     * @param documentsParams Array of document parameters
     * @return documentIds Array of created document IDs
     */
    function batchCreateDocuments(
        CreateDocumentParams[] calldata documentsParams
    ) external returns (uint256[] memory documentIds) {
        require(documentsParams.length <= 10, "Too many documents"); // Limit to prevent out of gas
        
        documentIds = new uint256[](documentsParams.length);
        
        for (uint256 i = 0; i < documentsParams.length; i++) {
            documentIds[i] = registry.createDocument(
                documentsParams[i].documentHash,
                documentsParams[i].isPublic,
                documentsParams[i].expiresAt,
                documentsParams[i].signers,
                documentsParams[i].encryptedKeys,
                documentsParams[i].accessUsers
            );
            
            emit DocumentWorkflowStarted(
                documentIds[i], 
                msg.sender, 
                uint16(documentsParams[i].signers.length)
            );
        }
    }
    
    /**
     * @dev Batch operation: sign multiple documents
     * @param signingsParams Array of signing parameters
     */
    function batchSignAndSynchronize(
        SignDocumentParams[] calldata signingsParams
    ) external {
        require(signingsParams.length <= 10, "Too many signatures"); // Limit to prevent out of gas
        
        for (uint256 i = 0; i < signingsParams.length; i++) {
            SignDocumentParams memory params = signingsParams[i];
            
            // Sign document
            registry.signDocument(params.documentId, params.signatureBase64);
            
            // Synchronize key
            keyManager.synchronizeKey(
                params.documentId,
                params.encryptedKey,
                params.keyHash
            );
            
            // Check workflow completion
            if (keyManager.isDocumentFullyComplete(params.documentId)) {
                (,uint16 totalSignatures) = registry.getDocumentInfo(params.documentId);
                (,uint16 synchronizedKeys,) = keyManager.getSynchronizationStatus(params.documentId);
                
                emit DocumentWorkflowCompleted(params.documentId, totalSignatures, synchronizedKeys);
            }
        }
    }
    
    /**
     * @dev Gets workflow status for document
     * @param documentId Document ID
     * @return stage Current stage (0-Created, 1-Signing, 2-Completed, 3-FullySynchronized)
     * @return progress Progress percentage (0-100)
     * @return details Stage details
     */
    function getWorkflowStatus(
        uint256 documentId
    ) external view returns (
        uint8 stage,
        uint8 progress,
        string memory details
    ) {
        (VeriDocRegistry.Document memory doc, uint16 currentSignatures) = registry.getDocumentInfo(documentId);
        (,uint16 synchronizedKeys, bool isFullySynchronized) = keyManager.getSynchronizationStatus(documentId);
        
        if (isFullySynchronized) {
            stage = 3; // FullySynchronized
            progress = 100;
            details = "Document fully completed with all signatures and keys synchronized";
        } else if (doc.isCompleted) {
            stage = 2; // Completed
            progress = 80 + (synchronizedKeys * 20 / doc.requiredSignatures);
            details = string(abi.encodePacked(
                "Document signed, synchronizing keys: ",
                _uint16ToString(synchronizedKeys),
                "/",
                _uint16ToString(doc.requiredSignatures)
            ));
        } else if (currentSignatures > 0) {
            stage = 1; // Signing
            progress = (currentSignatures * 80) / doc.requiredSignatures;
            details = string(abi.encodePacked(
                "Collecting signatures: ",
                _uint16ToString(currentSignatures),
                "/",
                _uint16ToString(doc.requiredSignatures)
            ));
        } else {
            stage = 0; // Created
            progress = 10;
            details = "Document created, waiting for signatures";
        }
    }
    
    /**
     * @dev Checks user permissions for document
     * @param documentId Document ID
     * @param user User
     * @return permissions Detailed access permissions
     */
    function checkUserPermissions(
        uint256 documentId,
        address user
    ) external view returns (
        bool canRead,
        bool canSign,
        bool canGetKeys,
        bool isOwner,
        string memory status
    ) {
        (canRead, canSign, isOwner) = registry.checkDocumentAccess(documentId, user);
        
        // Check key access (if user has signed or is owner)
        canGetKeys = isOwner || registry.hasSignedDocument(documentId, user);
        
        // Determine user status
        if (isOwner) {
            status = "Owner";
        } else if (registry.hasSignedDocument(documentId, user)) {
            status = "Signed";
        } else if (canSign) {
            status = "Invited to sign";
        } else if (canRead) {
            status = "Read access";
        } else {
            status = "No access";
        }
    }
    
    /**
     * @dev Gets system statistics
     * @return totalDocuments Total number of documents
     * @return completedDocuments Completed documents
     * @return totalSignatures Total number of signatures
     * @return totalSynchronizedKeys Total number of synchronized keys
     */
    function getSystemStats() external view returns (
        uint256 totalDocuments,
        uint256 completedDocuments,
        uint256 totalSignatures,
        uint256 totalSynchronizedKeys
    ) {
        (totalDocuments, totalSignatures) = registry.getGlobalStats();
        
        // Count completed documents and synchronized keys
        for (uint256 i = 1; i <= totalDocuments; i++) {
            (VeriDocRegistry.Document memory doc,) = registry.getDocumentInfo(i);
            if (doc.isCompleted) {
                completedDocuments++;
            }
            
            address[] memory syncSigners = keyManager.getSynchronizedSigners(i);
            totalSynchronizedKeys += syncSigners.length;
        }
    }
    
    /**
     * @dev Emergency function: revoke access to private document
     * @param documentId Document ID
     * @param user User
     */
    function emergencyRevokeAccess(
        uint256 documentId,
        address user
    ) external {
        // Only owner can revoke access
        (VeriDocRegistry.Document memory doc,) = registry.getDocumentInfo(documentId);
        require(doc.owner == msg.sender, "Only owner can revoke access");
        require(!doc.isPublic, "Cannot revoke access from public document");
        
        registry.revokeReadAccess(documentId, user);
        
        // Also revoke synchronized key if exists
        if (keyManager.isKeySynchronized(documentId, user)) {
            keyManager.revokeKey(documentId, user);
        }
    }
    
    // Helper functions
    
    function _uint16ToString(uint16 value) private pure returns (string memory) {
        if (value == 0) {
            return "0";
        }
        
        uint16 temp = value;
        uint256 digits;
        while (temp != 0) {
            digits++;
            temp /= 10;
        }
        
        bytes memory buffer = new bytes(digits);
        while (value != 0) {
            digits -= 1;
            buffer[digits] = bytes1(uint8(48 + uint256(value % 10)));
            value /= 10;
        }
        
        return string(buffer);
    }
    
    /**
     * @dev Gets addresses of all related contracts
     * @return registryAddr Main registry address
     * @return keyManagerAddr Key manager address
     * @return verifierAddr Verifier address
     */
    function getContractAddresses() external view returns (
        address registryAddr,
        address keyManagerAddr,
        address verifierAddr
    ) {
        return (address(registry), address(keyManager), address(verifier));
    }
}