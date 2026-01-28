
import { createClient } from '@supabase/supabase-js';

/**
 * URL do Supabase configurada com base no Project Ref extraído da chave fornecida.
 * Project Ref: qthwcbctwugfhkewcjkx
 */
const supabaseUrl = 'https://qthwcbctwugfhkewcjkx.supabase.co';
const supabaseKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InF0aHdjYmN0d3VnZmhrZXdjamt4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjkzODAwMTMsImV4cCI6MjA4NDk1NjAxM30.0T-D55mrHHL9OJW0V8-lktd99diDv94c5_KW7dDHeG0';

// Criamos o cliente garantindo que a URL seja uma string válida para conexão.
export const supabase = createClient(supabaseUrl, supabaseKey.trim());
