// TODO: Добавить подпись документа через блокчейн контракт



// import { NextRequest, NextResponse } from 'next/server';

// export async function POST(req: NextRequest, { params }: { params: { id: string } }) {
//   try {
//     const documentId = Number(params.id);
//     if (isNaN(documentId)) {
//       return NextResponse.json({ error: 'Некорректный id' }, { status: 400 });
//     }

//     const { signer_address, signature } = await req.json();
    
//     if (!signer_address || !signature) {
//       return NextResponse.json({ error: 'Требуются signer_address и signature' }, { status: 400 });
//     }

//     // TODO: Здесь должна быть логика подписания через блокчейн контракт
//     // Пока просто возвращаем успех
//     console.log(`Документ ${documentId} подписан пользователем ${signer_address}`);

//     return NextResponse.json({ 
//       success: true, 
//       message: 'Документ подписан',
//       document_id: documentId,
//       signer: signer_address
//     });

//   } catch (error) {
//     console.error('Ошибка подписания документа:', error);
//     return NextResponse.json({ error: 'Ошибка подписания документа' }, { status: 500 });
//   }
// }
import { NextRequest, NextResponse } from 'next/server';
import { createClient } from '@supabase/supabase-js';

// Supabase client
const supabase = createClient(
  process.env.SUPABASE_URL!,
  process.env.SUPABASE_SERVICE_ROLE_KEY!
);

export async function POST(
  req: NextRequest,
  { params }: { params: { id: string } }
) {
  try {
    const documentId = params.id; // UUID, so keep as string

    if (!documentId) {
      return NextResponse.json({ error: 'Invalid document ID' }, { status: 400 });
    }

    const {
      signer_address,
      signature_data,
      signature_hash,
      message_hash,
      blockchain_tx_hash,
    } = await req.json();

    if (!signer_address || !signature_data) {
      return NextResponse.json(
        { error: 'signer_address and signature_data are required' },
        { status: 400 }
      );
    }

    // TODO: blockchain verification before saving

    // Insert signature
    const { data, error } = await supabase
      .from('document_signatures')
      .insert({
        document_id: documentId,
        signer_address,
        signature_data,
        signature_hash: signature_hash || null,
        message_hash: message_hash || null,
        blockchain_tx_hash: blockchain_tx_hash || null,
      })
      .select();

    if (error) {
      console.error('Error saving signature:', error);
      return NextResponse.json(
        { error: 'Error saving signature', details: error.message },
        { status: 500 }
      );
    }

    console.log(`Document ${documentId} signed by ${signer_address}`);

    return NextResponse.json({
      success: true,
      message: 'Document signed and saved',
      document_id: documentId,
      signer: signer_address,
      signature: data[0],
    });
  } catch (error) {
    console.error('Error while signing document:', error);
    return NextResponse.json(
      { error: 'Error while signing document' },
      { status: 500 }
    );
  }
}
