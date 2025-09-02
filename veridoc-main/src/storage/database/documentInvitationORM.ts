import { createClient, SupabaseClient } from '@supabase/supabase-js';
import { Invitation, Document, CreateInvitationInput, CreateDocumentInput, InvitationWithDocument } from './types';

export class DocumentInvitationORM {
  private supabase: SupabaseClient;

  constructor(supabaseUrl: string, supabaseKey: string) {
    this.supabase = createClient(supabaseUrl, supabaseKey);
  }

  async createDocument(documentData: CreateDocumentInput): Promise<Document | null> {
    try {
      const { data, error } = await this.supabase
        .from('documents')
        .insert([documentData])
        .select()
        .single();
      if (error) {
        console.error('Error creating document:', error);
        return null;
      }
      return data as Document;
    } catch (error) {
      console.error('Unexpected error while creating document:', error);
      return null;
    }
  }

  async createInvitation(invitationData: CreateInvitationInput): Promise<Invitation | null> {
    try {
      const { data, error } = await this.supabase
        .from('invitations')
        .insert([invitationData])
        .select()
        .single();
      if (error) {
        console.error('Error creating invitation:', error);
        return null;
      }
      return data as Invitation;
    } catch (error) {
      console.error('Unexpected error while creating invitation:', error);
      return null;
    }
  }

  async getInvitationsByWalletAddress(walletAddress: string): Promise<Invitation[]> {
    try {
      const { data, error } = await this.supabase
        .from('invitations')
        .select('*')
        .eq('wallet_address', walletAddress);
      if (error) {
        console.error('Error getting invitations by wallet_address:', error);
        return [];
      }
      return data as Invitation[];
    } catch (error) {
      console.error('Unexpected error while getting invitations by wallet_address:', error);
      return [];
    }
  }

  async getInvitationsWithDocumentsByWalletAddress(walletAddress: string): Promise<InvitationWithDocument[]> {
    try {
      const { data, error } = await this.supabase
        .from('invitations')
        .select(`*, documents (*)`)
        .eq('wallet_address', walletAddress);
      if (error) {
        console.error('Error getting invitations with documents by wallet_address:', error);
        return [];
      }
      return data as InvitationWithDocument[];
    } catch (error) {
      console.error('Unexpected error while getting invitations with documents by wallet_address:', error);
      return [];
    }
  }

  async getInvitationsByDocumentId(documentId: number): Promise<Invitation[]> {
    try {
      const { data, error } = await this.supabase
        .from('invitations')
        .select('*')
        .eq('document_id', documentId);
      if (error) {
        console.error('Error getting invitations by document_id:', error);
        return [];
      }
      return data as Invitation[];
    } catch (error) {
      console.error('Unexpected error while getting invitations:', error);
      return [];
    }
  }

  async updateInvitationStatus(
    invitationId: number,
    status: 'pending' | 'key_provided' | 'ready' | 'signed',
    additionalData?: { public_key?: string; encrypted_aes_key?: string }
  ): Promise<Invitation | null> {
    try {
      const updateData: any = { status };
      if (additionalData?.public_key) {
        updateData.public_key = additionalData.public_key;
      }
      if (additionalData?.encrypted_aes_key) {
        updateData.encrypted_aes_key = additionalData.encrypted_aes_key;
      }
      const { data, error } = await this.supabase
        .from('invitations')
        .update(updateData)
        .eq('id', invitationId)
        .select()
        .single();
      if (error) {
        console.error('Error updating invitation status:', error);
        return null;
      }
      return data as Invitation;
    } catch (error) {
      console.error('Unexpected error while updating invitation status:', error);
      return null;
    }
  }

  async getAllInvitationsWithDocuments(): Promise<InvitationWithDocument[]> {
    try {
      const { data, error } = await this.supabase
        .from('invitations')
        .select(`*, documents (*)`);
      if (error) {
        console.error('Error getting all invitations with documents:', error);
        return [];
      }
      return data as InvitationWithDocument[];
    } catch (error) {
      console.error('Unexpected error while getting all invitations with documents:', error);
      return [];
    }
  }

  async createDocumentWithInvitations(
    documentData: CreateDocumentInput,
    invitationsData: Omit<CreateInvitationInput, 'document_id'>[]
  ): Promise<{ document: Document; invitations: Invitation[] } | null> {
    try {
      const document = await this.createDocument(documentData);
      if (!document) {
        return null;
      }
      const invitations: Invitation[] = [];
      for (const invitationData of invitationsData) {
        const invitation = await this.createInvitation({
          ...invitationData,
          document_id: document.id
        });
        if (invitation) {
          invitations.push(invitation);
        }
      }
      return { document, invitations };
    } catch (error) {
      console.error('Error creating document with invitations:', error);
      return null;
    }
  }

  async getDocumentById(id: number): Promise<Document | null> {
    try {
      const { data, error } = await this.supabase
        .from('documents')
        .select('*')
        .eq('id', id)
        .single();
      if (error) {
        console.error('Error getting document by id:', error);
        return null;
      }
      return data as Document;
    } catch (error) {
      console.error('Unexpected error while getting document by id:', error);
      return null;
    }
  }

  /**
   * Get all documents where user is either creator or invited as signer
   */
  async getDocumentsByWalletAddress(walletAddress: string): Promise<Document[]> {
  try {
    // ✅ Get documents where user is the owner (not creator)
    const { data: ownedDocs, error: ownedError } = await this.supabase
      .from('documents')
      .select('*')
      .eq('owner_address', walletAddress);  // <-- FIXED

    if (ownedError) {
      console.error('Error getting documents owned by user:', ownedError);
      return [];
    }

    // ✅ Get invitations where user is signer
    const { data: invitations, error: invError } = await this.supabase
      .from('invitations')
      .select('document_id')
      .eq('wallet_address', walletAddress);

    if (invError) {
      console.error('Error getting user invitations:', invError);
      return ownedDocs as Document[];
    }

    const invitedDocIds = (invitations as { document_id: string }[]).map(i => i.document_id);

    // ✅ Get documents where user is invited
    let invitedDocs: Document[] = [];
    if (invitedDocIds.length > 0) {
      const { data: docs, error: docsError } = await this.supabase
        .from('documents')
        .select('*')
        .in('document_id', invitedDocIds); // <-- use document_id not id if that’s your foreign key

      if (docsError) {
        console.error('Error getting documents by invitations:', docsError);
      } else {
        invitedDocs = docs as Document[];
      }
    }

    // ✅ Combine and remove duplicates
    const allDocs = [...(ownedDocs as Document[]), ...invitedDocs];
    const uniqueDocs = allDocs.filter(
      (doc, idx, arr) => arr.findIndex(d => d.id === doc.id) === idx
    );

    return uniqueDocs;
  } catch (error) {
    console.error('Unexpected error while getting user documents:', error);
    return [];
  }
}

}