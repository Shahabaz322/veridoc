// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./Registry.sol";
import "./KeyManager.sol";

/**
 * @title VeriDocVerifier
 * @dev Document and signature verification for VeriDoc
 * Works with MetaMask signatures in base64 format
 */
contract VeriDocVerifier {
    
    VeriDocRegistry public immutable veriDocRegistry;
    VeriDocKeyManager public immutable keyManager;
    
    // Verification result structure
    struct VerificationResult {
        bool exists;                    // Does the document exist
        bool isValid;                   // Is the document valid
        bool isCompleted;              // Is the document completed
        bool isFullySynchronized;      // Are all keys synchronized
        address owner;                 // Owner
        uint16 totalSignatures;        // Total number of signatures
        uint16 requiredSignatures;     // Required number
        uint32 createdAt;             // Creation time
        uint32 completedAt;           // Completion time (0 if not completed)
        address[] signers;             // List of signers
    }
    
    // Detailed signature information structure
    struct SignatureDetails {
        address signer;                // Signer
        string signatureBase64;        // Signature in base64 (from MetaMask)
        bytes32 signatureHash;         // Keccak256 hash of signature
        uint32 signedAt;              // Signing time
        bool hasKey;                  // Is the key synchronized
        string encryptedKey;          // Encrypted key (if available)
    }
    
    // Events for verification
    event DocumentVerified(
        uint256 indexed documentId,
        bytes32 indexed documentHash,
        address indexed verifier,
        bool isValid,
        uint32 verifiedAt
    );
    
    event SignatureVerified(
        uint256 indexed documentId,
        address indexed signer,
        bool isValid,
        uint32 verifiedAt
    );
    
    constructor(address _veriDocRegistry, address _keyManager) {
        require(_veriDocRegistry != address(0), "Invalid registry address");
        require(_keyManager != address(0), "Invalid key manager address");
        
        veriDocRegistry = VeriDocRegistry(_veriDocRegistry);
        keyManager = VeriDocKeyManager(_keyManager);
    }
    
    /**
     * @dev Full document verification by hash
     * @param documentHash Keccak256 hash of the document
     * @return result Verification result
     */
    function verifyDocument(bytes32 documentHash) external returns (VerificationResult memory result) {
        require(documentHash != bytes32(0), "Invalid document hash");
        
        // Get basic document information
        (bool exists, bool isCompleted, address owner, uint16 currentSignatures, uint16 requiredSignatures) = 
            veriDocRegistry.verifyDocumentByHash(documentHash);
        
        if (!exists) {
            emit DocumentVerified(0, documentHash, msg.sender, false, uint32(block.timestamp));
            return result; // Return empty structure
        }
        
        uint256 documentId = _getDocumentIdByHash(documentHash);
        
        // Get detailed information
        (VeriDocRegistry.Document memory doc,) = veriDocRegistry.getDocumentInfo(documentId);
        
        // Check expiration
        bool isValid = (doc.expiresAt == 0 || doc.expiresAt > block.timestamp);
        
        // Get signers
        (address[] memory signers,,) = veriDocRegistry.getDocumentSignatures(documentId);
        
        // Check key synchronization
        bool isFullySynchronized = keyManager.isDocumentFullyComplete(documentId);
        
        // Completion time (find the last signature)
        uint32 completedAt = 0;
        if (isCompleted && signers.length > 0) {
            (,, uint32[] memory signedTimes) = veriDocRegistry.getDocumentSignatures(documentId);
            for (uint256 i = 0; i < signedTimes.length; i++) {
                if (signedTimes[i] > completedAt) {
                    completedAt = signedTimes[i];
                }
            }
        }
        
        result = VerificationResult({
            exists: true,
            isValid: isValid,
            isCompleted: isCompleted,
            isFullySynchronized: isFullySynchronized,
            owner: owner,
            totalSignatures: currentSignatures,
            requiredSignatures: requiredSignatures,
            createdAt: doc.createdAt,
            completedAt: completedAt,
            signers: signers
        });
        
        emit DocumentVerified(documentId, documentHash, msg.sender, isValid, uint32(block.timestamp));
    }
    
    /**
     * @dev Verification of a specific signature in a document
     * @param documentId Document ID
     * @param signer Signer address
     * @return isValid Is the signature valid
     * @return signatureHash Signature hash
     * @return signedAt Signing time
     */
    function verifySignature(
        uint256 documentId,
        address signer
    ) external returns (
        bool isValid,
        bytes32 signatureHash,
        uint32 signedAt
    ) {
        require(_documentExists(documentId), "Document does not exist");
        require(signer != address(0), "Invalid signer address");
        
        // Check that the signer actually signed
        bool hasSigned = veriDocRegistry.hasSignedDocument(documentId, signer);
        
        if (hasSigned) {
            // Get signature details
            (address[] memory signers, bytes32[] memory signatureHashes, uint32[] memory signedTimes) = 
                veriDocRegistry.getDocumentSignatures(documentId);
            
            // Find the specific signer's signature
            for (uint256 i = 0; i < signers.length; i++) {
                if (signers[i] == signer) {
                    isValid = true;
                    signatureHash = signatureHashes[i];
                    signedAt = signedTimes[i];
                    break;
                }
            }
        }
        
        emit SignatureVerified(documentId, signer, isValid, uint32(block.timestamp));
    }
    
    /**
     * @dev Gets detailed information about all document signatures
     * @param documentId Document ID
     * @return signatures Array of detailed signature information
     */
    function getSignatureDetails(
        uint256 documentId
    ) external view returns (SignatureDetails[] memory signatures) {
        require(_documentExists(documentId), "Document does not exist");
        require(_canAccessSignatures(documentId, msg.sender), "Access denied");
        
        // Get signatures from the main contract
        (address[] memory signers, bytes32[] memory signatureHashes, uint32[] memory signedTimes) = 
            veriDocRegistry.getDocumentSignatures(documentId);
        
        signatures = new SignatureDetails[](signers.length);
        
        for (uint256 i = 0; i < signers.length; i++) {
            // Convert hash back to base64 (approximately, for display)
            string memory signatureBase64 = _hashToBase64Representation(signatureHashes[i]);
            
            // Check key synchronization
            bool hasKey = keyManager.isKeySynchronized(documentId, signers[i]);
            string memory encryptedKey = "";
            
            if (hasKey) {
                try keyManager.getSynchronizedKey(documentId, signers[i]) returns (
                    string memory key, bytes32, uint32, bool isActive
                ) {
                    if (isActive) {
                        encryptedKey = key;
                    }
                } catch {
                    // If no access to the key, leave empty
                }
            }
            
            signatures[i] = SignatureDetails({
                signer: signers[i],
                signatureBase64: signatureBase64,
                signatureHash: signatureHashes[i],
                signedAt: signedTimes[i],
                hasKey: hasKey,
                encryptedKey: encryptedKey
            });
        }
    }
    
    /**
     * @dev Batch verification of multiple documents
     * @param documentHashes Array of document hashes
     * @return results Array of verification results
     */
    function batchVerifyDocuments(
        bytes32[] calldata documentHashes
    ) external view returns (VerificationResult[] memory results) {
        require(documentHashes.length <= 50, "Too many documents"); // Limit to prevent out of gas
        
        results = new VerificationResult[](documentHashes.length);
        
        for (uint256 i = 0; i < documentHashes.length; i++) {
            bytes32 hash = documentHashes[i];
            
            // Get basic information
            (bool exists, bool isCompleted, address owner, uint16 currentSignatures, uint16 requiredSignatures) = 
                veriDocRegistry.verifyDocumentByHash(hash);
            
            if (exists) {
                uint256 documentId = _getDocumentIdByHash(hash);
                (VeriDocRegistry.Document memory doc,) = veriDocRegistry.getDocumentInfo(documentId);
                
                bool isValid = (doc.expiresAt == 0 || doc.expiresAt > block.timestamp);
                bool isFullySynchronized = keyManager.isDocumentFullyComplete(documentId);
                
                (address[] memory signers,,) = veriDocRegistry.getDocumentSignatures(documentId);
                
                results[i] = VerificationResult({
                    exists: true,
                    isValid: isValid,
                    isCompleted: isCompleted,
                    isFullySynchronized: isFullySynchronized,
                    owner: owner,
                    totalSignatures: currentSignatures,
                    requiredSignatures: requiredSignatures,
                    createdAt: doc.createdAt,
                    completedAt: 0, // For gas savings, don't calculate in batch
                    signers: signers
                });
            }
            // If document doesn't exist, default empty structure remains
        }
    }
    
    /**
     * @dev Checks authenticity of MetaMask signature (simplified version)
     * @param documentId Document ID
     * @param signer Signer address
     * @param signatureBase64 Signature in base64 from MetaMask
     * @return isValid Does the signature match what's recorded in blockchain
     */
    function validateMetaMaskSignature(
        uint256 documentId,
        address signer,
        string calldata signatureBase64
    ) external view returns (bool isValid) {
        require(_documentExists(documentId), "Document does not exist");
        require(signer != address(0), "Invalid signer address");
        require(bytes(signatureBase64).length > 0, "Invalid signature");
        
        // Convert base64 signature to hash
        bytes32 providedHash = keccak256(bytes(signatureBase64));
        
        // Get recorded signature
        (address[] memory signers, bytes32[] memory signatureHashes,) = 
            veriDocRegistry.getDocumentSignatures(documentId);
        
        // Look for match
        for (uint256 i = 0; i < signers.length; i++) {
            if (signers[i] == signer && signatureHashes[i] == providedHash) {
                isValid = true;
                break;
            }
        }
    }
    
    /**
     * @dev Gets complete document information for public verification
     * @param documentHash Document hash
     * @return basicInfo Basic information
     * @return signatureDetails Signature details (public part only)
     */
    function getPublicVerificationInfo(
        bytes32 documentHash
    ) external view returns (
        VerificationResult memory basicInfo,
        SignatureDetails[] memory signatureDetails
    ) {
        // Get basic information
        (bool exists, bool isCompleted, address owner, uint16 currentSignatures, uint16 requiredSignatures) = 
            veriDocRegistry.verifyDocumentByHash(documentHash);
        
        if (!exists) {
            return (basicInfo, signatureDetails); // Return empty structures
        }
        
        uint256 documentId = _getDocumentIdByHash(documentHash);
        (VeriDocRegistry.Document memory doc,) = veriDocRegistry.getDocumentInfo(documentId);
        
        // Check if document is public or we have access
        if (!doc.isPublic) {
            (bool canRead,,) = veriDocRegistry.checkDocumentAccess(documentId, msg.sender);
            if (!canRead) {
                // Return only basic information without signature details
                basicInfo.exists = true;
                basicInfo.isValid = false; // Show as inaccessible
                return (basicInfo, signatureDetails);
            }
        }
        
        bool isValid = (doc.expiresAt == 0 || doc.expiresAt > block.timestamp);
        bool isFullySynchronized = keyManager.isDocumentFullyComplete(documentId);
        
        (address[] memory signers, bytes32[] memory signatureHashes, uint32[] memory signedTimes) = 
            veriDocRegistry.getDocumentSignatures(documentId);
        
        // Fill basic information
        basicInfo = VerificationResult({
            exists: true,
            isValid: isValid,
            isCompleted: isCompleted,
            isFullySynchronized: isFullySynchronized,
            owner: owner,
            totalSignatures: currentSignatures,
            requiredSignatures: requiredSignatures,
            createdAt: doc.createdAt,
            completedAt: 0,
            signers: signers
        });
        
        // Fill signature details (without encrypted keys for public access)
        signatureDetails = new SignatureDetails[](signers.length);
        for (uint256 i = 0; i < signers.length; i++) {
            signatureDetails[i] = SignatureDetails({
                signer: signers[i],
                signatureBase64: _hashToBase64Representation(signatureHashes[i]),
                signatureHash: signatureHashes[i],
                signedAt: signedTimes[i],
                hasKey: keyManager.isKeySynchronized(documentId, signers[i]),
                encryptedKey: "" // Don't show keys in public API
            });
        }
    }
    
    // Private helper functions
    
    function _documentExists(uint256 documentId) private view returns (bool) {
        return documentId <= veriDocRegistry.getTotalDocuments() && documentId > 0;
    }
    
    function _getDocumentIdByHash(bytes32 documentHash) private view returns (uint256) {
        return veriDocRegistry.hashToDocumentId(documentHash);
    }
    
    function _canAccessSignatures(uint256 documentId, address user) private view returns (bool) {
        (bool canRead,, bool isOwner) = veriDocRegistry.checkDocumentAccess(documentId, user);
        return canRead || isOwner;
    }
    
    function _hashToBase64Representation(bytes32 hash) private pure returns (string memory) {
        // Simplified hash representation as base64 (for display)
        // In reality, a full base64 library is needed
        return string(abi.encodePacked("hash:", _bytes32ToString(hash)));
    }
    
    function _bytes32ToString(bytes32 data) private pure returns (string memory) {
        bytes memory alphabet = "0123456789abcdef";
        bytes memory str = new bytes(64);
        for (uint256 i = 0; i < 32; i++) {
            str[i*2] = alphabet[uint8(data[i] >> 4)];
            str[1+i*2] = alphabet[uint8(data[i] & 0x0f)];
        }
        return string(str);
    }
}