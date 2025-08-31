export interface Invitation {
  id: string;
  document_id: number;
  wallet_address: string;
  public_key?: string;
  encrypted_aes_key?: string;
  status: 'pending' | 'key_provided' | 'ready' | 'signed';
  created_at: string;
}

export interface Document {
  id: string; // UUID in Supabase
  document_id: number;
  title: string;
  description?: string;
  file_path: string; // This matches your file_url concept
  file_size: number;
  file_type: string;
  document_hash: string; // This matches your hash
  owner_address: string; // Changed from creator_address to match DB
  required_signatures: number;
  current_signatures: number;
  is_public: boolean; // Inverse of is_encrypted
  is_completed: boolean;
  expires_at?: string;
  created_at: string;
  updated_at?: string;
  blockchain_tx_hash?: string; // This matches your blockchain_tx
}

// Keep your other interfaces but align with the actual DB structure
export interface Invitation {
  id: string;
  document_id: number;
  wallet_address: string;
  public_key?: string;
  encrypted_aes_key?: string;
  status: 'pending' | 'key_provided' | 'ready' | 'signed';
  created_at: string;
}

export interface CreateInvitationInput {
  document_id: string;
  wallet_address: string;
  public_key?: string;
  encrypted_aes_key?: string;
  status: 'pending' | 'key_provided' | 'ready' | 'signed';
}

// Updated to match the actual DB schema
export interface CreateDocumentInput {
  title: string;
  description?: string;
  file_path: string; // Changed from file_url
  file_size: number;
  file_type: string;
  document_hash: string; // Changed from hash
  owner_address: string; // Changed from creator_address
  required_signatures?: number;
  is_public: boolean; // Changed from is_encrypted (inverse logic)
  expires_at?: string;
  blockchain_tx_hash?: string; // Changed from blockchain_tx
}

export interface InvitationWithDocument extends Invitation {
  documents: Document;
}

export type UserPKP = {
  id: number;
  wallet_address: string;
  token_id: string;
  public_key: string;
  eth_address?: string;
  created_at: string;
};

export type CreateUserPKPInput = {
  wallet_address: string;
  token_id: string;
  public_key: string;
  eth_address?: string;
};

export interface EncryptedDocument {
  id: number;
  document_id: number;
  ciphertext: string;
  data_to_encrypt_hash: string;
  access_control_conditions: string; // JSON string
  created_at: string;
}

export interface CreateEncryptedDocumentInput {
  document_id: number;
  ciphertext: string;
  data_to_encrypt_hash: string;
  access_control_conditions: string;
}

// Utility functions to help with the field name differences
export function mapLegacyDocumentToNew(oldDoc: {
  hash: string;
  title: string;
  creator_address: string;
  file_url: string;
  is_encrypted: boolean;
  blockchain_tx?: string;
}): Partial<CreateDocumentInput> {
  return {
    title: oldDoc.title,
    document_hash: oldDoc.hash,
    owner_address: oldDoc.creator_address,
    file_path: oldDoc.file_url,
    is_public: !oldDoc.is_encrypted, // Inverse logic
    blockchain_tx_hash: oldDoc.blockchain_tx,
  };
}

// Helper function to work with your existing frontend code
export function getDocumentCreatorAddress(doc: Document): string {
  return doc.owner_address; // Map the DB field to what your frontend expects
}