import { createClient, SupabaseClient } from '@supabase/supabase-js';
import { EncryptedDocument, CreateEncryptedDocumentInput } from './types';

export class EncryptedDocumentORM {
  private supabase: SupabaseClient;

  constructor(supabaseUrl: string, supabaseKey: string) {
    this.supabase = createClient(supabaseUrl, supabaseKey);
  }

  async createEncryptedDocument(data: CreateEncryptedDocumentInput): Promise<EncryptedDocument | null> {
    try {
      const { data: inserted, error } = await this.supabase
        .from('encrypted_documents')
        .insert([data])
        .select()
        .single();
      if (error) {
        console.error('Error creating encrypted document:', error);
        return null;
      }
      return inserted as EncryptedDocument;
    } catch (error) {
      console.error('Unexpected error while creating encrypted document:', error);
      return null;
    }
  }

  async getEncryptedDocumentByDocumentId(documentId: number): Promise<EncryptedDocument | null> {
    try {
      const { data, error } = await this.supabase
        .from('encrypted_documents')
        .select('*')
        .eq('document_id', documentId)
        .single();
      if (error) {
        if (error.code !== 'PGRST116') {
          console.error('Error getting encrypted document by document_id:', error);
        }
        return null;
      }
      return data as EncryptedDocument;
    } catch (error) {
      console.error('Unexpected error while getting encrypted document:', error);
      return null;
    }
  }
}