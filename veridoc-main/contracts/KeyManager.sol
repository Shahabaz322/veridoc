// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./Registry.sol";

/**
 * @title VeriDocKeyManager
 * @dev Management of encrypted keys for VeriDoc
 * Implements the "key synchronization" logic from README.md
 */
contract VeriDocKeyManager {
    
    VeriDocRegistry public immutable veriDocRegistry;
    
    // Structure for synchronized key (after signing)
    struct SynchronizedKey {
        string encryptedKey;        // Key encrypted with signer's private key
        bytes32 keyHash;           // Hash for verification
        uint32 synchronizedAt;     // Synchronization timestamp
        bool isActive;             // Whether the key is active
    }
    
    // Mappings for synchronized keys
    mapping(uint256 => mapping(address => SynchronizedKey)) public synchronizedKeys; // documentId => signer => key
    mapping(uint256 => address[]) public synchronizedSigners; // documentId => signers who synchronized
    
    // Events
    event KeySynchronized(
        uint256 indexed documentId,
        address indexed signer,
        bytes32 keyHash,
        uint32 synchronizedAt
    );
    
    event KeyRevoked(
        uint256 indexed documentId,
        address indexed signer,
        uint32 revokedAt
    );
    
    constructor(address _veriDocRegistry) {
        require(_veriDocRegistry != address(0), "Invalid registry address");
        veriDocRegistry = VeriDocRegistry(_veriDocRegistry);
    }
    
    /**
     * @dev Synchronizes key after document signing
     * Implements step 4 from README.md: "creates new encrypted key"
     * @param documentId Document ID
     * @param encryptedKey Key encrypted with signer's private key
     * @param keyHash Key hash for verification
     */
    function synchronizeKey(
        uint256 documentId,
        string calldata encryptedKey,
        bytes32 keyHash
    ) external {
        // Check that user has signed the document
        require(_hasSignedDocument(documentId, msg.sender), "Document not signed by user");
        require(bytes(encryptedKey).length > 0, "Invalid encrypted key");
        require(keyHash != bytes32(0), "Invalid key hash");
        require(!synchronizedKeys[documentId][msg.sender].isActive, "Key already synchronized");
        
        // Save synchronized key
        synchronizedKeys[documentId][msg.sender] = SynchronizedKey({
            encryptedKey: encryptedKey,
            keyHash: keyHash,
            synchronizedAt: uint32(block.timestamp),
            isActive: true
        });
        
        // Add to list of synchronized signers
        synchronizedSigners[documentId].push(msg.sender);
        
        emit KeySynchronized(documentId, msg.sender, keyHash, uint32(block.timestamp));
    }
    
    /**
     * @dev Gets synchronized key of a signer
     * @param documentId Document ID
     * @param signer Signer address
     * @return encryptedKey Encrypted key
     * @return keyHash Key hash
     * @return synchronizedAt Synchronization timestamp
     * @return isActive Whether the key is active
     */
    function getSynchronizedKey(
        uint256 documentId,
        address signer
    ) external view returns (
        string memory encryptedKey,
        bytes32 keyHash,
        uint32 synchronizedAt,
        bool isActive
    ) {
        require(_canAccessKey(documentId, signer, msg.sender), "Access denied");
        
        SynchronizedKey memory key = synchronizedKeys[documentId][signer];
        return (key.encryptedKey, key.keyHash, key.synchronizedAt, key.isActive);
    }
    
    /**
     * @dev Gets all signers who have synchronized keys
     * @param documentId Document ID
     * @return signers Array of signer addresses
     */
    function getSynchronizedSigners(uint256 documentId) external view returns (address[] memory) {
        require(_documentExists(documentId), "Document does not exist");
        return synchronizedSigners[documentId];
    }
    
    /**
     * @dev Revokes synchronized key (only document owner)
     * @param documentId Document ID
     * @param signer Signer address
     */
    function revokeKey(uint256 documentId, address signer) external {
        require(_documentExists(documentId), "Document does not exist");
        require(_isDocumentOwner(documentId, msg.sender), "Only owner can revoke keys");
        require(synchronizedKeys[documentId][signer].isActive, "Key not active");
        
        synchronizedKeys[documentId][signer].isActive = false;
        
        emit KeyRevoked(documentId, signer, uint32(block.timestamp));
    }
    
    /**
     * @dev Checks if signer has synchronized their key
     * @param documentId Document ID
     * @param signer Signer address
     * @return synchronized Whether the key is synchronized
     */
    function isKeySynchronized(uint256 documentId, address signer) external view returns (bool) {
        return synchronizedKeys[documentId][signer].isActive;
    }
    
    /**
     * @dev Gets synchronization statistics for a document
     * @param documentId Document ID
     * @return totalSigned Total number of signatures
     * @return totalSynchronized Number of synchronized keys
     * @return isFullySynchronized Whether all signers have synchronized keys
     */
    function getSynchronizationStatus(uint256 documentId) external view returns (
        uint16 totalSigned,
        uint16 totalSynchronized,
        bool isFullySynchronized
    ) {
        require(_documentExists(documentId), "Document does not exist");
        
        (,uint16 currentSignatures) = veriDocRegistry.getDocumentInfo(documentId);
        totalSigned = currentSignatures;
        totalSynchronized = uint16(synchronizedSigners[documentId].length);
        isFullySynchronized = (totalSigned > 0 && totalSigned == totalSynchronized);
    }
    
    /**
     * @dev Batch key synchronization (to save gas)
     * @param documentIds Array of document IDs
     * @param encryptedKeys Array of encrypted keys
     * @param keyHashes Array of key hashes
     */
    function batchSynchronizeKeys(
        uint256[] calldata documentIds,
        string[] calldata encryptedKeys,
        bytes32[] calldata keyHashes
    ) external {
        require(documentIds.length == encryptedKeys.length, "Array length mismatch");
        require(documentIds.length == keyHashes.length, "Array length mismatch");
        require(documentIds.length <= 10, "Too many operations"); // Limit to prevent out of gas
        
        for (uint256 i = 0; i < documentIds.length; i++) {
            // Check each document and synchronize key
            if (_hasSignedDocument(documentIds[i], msg.sender) && 
                !synchronizedKeys[documentIds[i]][msg.sender].isActive) {
                
                synchronizedKeys[documentIds[i]][msg.sender] = SynchronizedKey({
                    encryptedKey: encryptedKeys[i],
                    keyHash: keyHashes[i],
                    synchronizedAt: uint32(block.timestamp),
                    isActive: true
                });
                
                synchronizedSigners[documentIds[i]].push(msg.sender);
                
                emit KeySynchronized(documentIds[i], msg.sender, keyHashes[i], uint32(block.timestamp));
            }
        }
    }
    
    /**
     * @dev Checks if document is signed by all parties and all keys are synchronized
     * @param documentId Document ID
     * @return isComplete Whether document is fully complete
     */
    function isDocumentFullyComplete(uint256 documentId) external view returns (bool isComplete) {
        require(_documentExists(documentId), "Document does not exist");
        
        (VeriDocRegistry.Document memory doc,) = veriDocRegistry.getDocumentInfo(documentId);
        
        // Document must be completed (all signatures) and all keys synchronized
        if (!doc.isCompleted) {
            return false;
        }
        
        uint16 synchronizedCount = uint16(synchronizedSigners[documentId].length);
        return (synchronizedCount == doc.requiredSignatures);
    }
    
    // Private functions for checks
    
    function _documentExists(uint256 documentId) private view returns (bool) {
        return documentId <= veriDocRegistry.getTotalDocuments() && documentId > 0;
    }
    
    function _hasSignedDocument(uint256 documentId, address signer) private view returns (bool) {
        return veriDocRegistry.hasSignedDocument(documentId, signer);
    }
    
    function _isDocumentOwner(uint256 documentId, address user) private view returns (bool) {
        (VeriDocRegistry.Document memory doc,) = veriDocRegistry.getDocumentInfo(documentId);
        return doc.owner == user;
    }
    
    function _canAccessKey(uint256 documentId, address signer, address requester) private view returns (bool) {
        // Document owner can get any key
        if (_isDocumentOwner(documentId, requester)) {
            return true;
        }
        
        // Signer can only get their own key
        if (signer == requester) {
            return true;
        }
        
        // Other signers can get each other's keys (for decryption)
        return _hasSignedDocument(documentId, requester);
    }
}