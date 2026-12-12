import express from 'express'
import cors from 'cors'
import { createClient } from '@supabase/supabase-js'
import pdfParse from 'pdf-parse'

const app = express()

app.use(cors({
  origin: process.env.FRONTEND_URL || 'http://localhost:5173',
  credentials: true,
}))
app.use(express.json({ limit: '1mb' }))

app.get('/api/health', (_req, res) => {
  res.json({ status: 'ok', message: 'AI Study Platform API is running' })
})

app.post('/api/summaries/generate', async (req, res) => {
  try {
    const authorization = req.header('authorization') || ''
    const token = authorization.startsWith('Bearer ') ? authorization.slice(7) : ''
    const { lectureId } = req.body || {}

    if (!token) return res.status(401).json({ error: 'Please sign in to generate a summary.' })
    if (typeof lectureId !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(lectureId)) {
      return res.status(400).json({ error: 'Choose a valid lecture first.' })
    }

    const supabaseUrl = process.env.SUPABASE_URL
    const supabaseAnonKey = process.env.SUPABASE_ANON_KEY
    const openAiKey = process.env.OPENAI_API_KEY
    if (!supabaseUrl || !supabaseAnonKey) return res.status(500).json({ error: 'The backend Supabase environment variables are missing.' })
    if (!openAiKey) return res.status(503).json({ error: 'AI is not configured yet. Add OPENAI_API_KEY to the Vercel project environment variables, then redeploy.' })

    // Use the caller's JWT for every database and Storage operation so RLS
    // continues to enforce lecture ownership. No service-role key is needed.
    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: `Bearer ${token}` } },
    })
    const { data: authData, error: authError } = await supabase.auth.getUser(token)
    if (authError || !authData.user) return res.status(401).json({ error: 'Your session is invalid. Please sign in again.' })

    const { data: lecture, error: lectureError } = await supabase
      .from('lectures').select('id,title,file_url').eq('id', lectureId).eq('user_id', authData.user.id).maybeSingle()
    if (lectureError) throw lectureError
    if (!lecture) return res.status(404).json({ error: 'Lecture not found in your account.' })

    const { data: pdfBlob, error: fileError } = await supabase.storage.from('lectures').download(lecture.file_url)
    if (fileError) throw fileError
    if (!pdfBlob) return res.status(404).json({ error: 'The lecture PDF could not be downloaded.' })
    const pdfBuffer = Buffer.from(await pdfBlob.arrayBuffer())
    if (pdfBuffer.length > 20 * 1024 * 1024) return res.status(413).json({ error: 'This PDF is larger than the 20 MB limit.' })

    const parsed = await pdfParse(pdfBuffer)
    const lectureText = (parsed.text || '').replace(/\u0000/g, '').trim()
    if (lectureText.length < 80) return res.status(422).json({ error: 'No readable text was found in this PDF. If it is a scanned document, upload a text-based PDF instead.' })

    const inputText = lectureText.slice(0, 90000)
    const aiResponse = await fetch('https://api.openai.com/v1/chat/completions', {
      method: 'POST',
      headers: { Authorization: `Bearer ${openAiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        model: 'gpt-4o-mini',
        temperature: 0.2,
        messages: [
          { role: 'system', content: 'You are an academic study assistant. Create accurate, well-organized lecture notes using only the supplied lecture text. Preserve important definitions, concepts, formulas, examples, and terminology. Do not invent missing facts. Use clear headings and concise bullet points. End with a short key-points recap.' },
          { role: 'user', content: `Create a comprehensive but easy-to-study summary for this lecture: "${lecture.title}". If the source is incomplete, state that clearly.\n\nLECTURE TEXT:\n${inputText}` },
        ],
      }),
      signal: AbortSignal.timeout(90000),
    })
    const aiPayload = await aiResponse.json() as any
    if (!aiResponse.ok) {
      const detail = aiPayload?.error?.message
      return res.status(aiResponse.status === 429 ? 429 : 502).json({ error: detail || 'The AI provider could not generate the summary.' })
    }
    const content = aiPayload?.choices?.[0]?.message?.content?.trim()
    if (!content) return res.status(502).json({ error: 'The AI provider returned an empty summary. Please try again.' })

    const { error: saveError } = await supabase.from('summaries').insert({ lecture_id: lecture.id, content })
    if (saveError) throw saveError

    return res.json({ summary: content, lectureId: lecture.id })
  } catch (error) {
    console.error('Summary generation failed:', error)
    return res.status(500).json({ error: 'Summary generation failed. Check that the PDF is readable and your Supabase and OpenAI settings are correct.' })
  }
})

export default app
