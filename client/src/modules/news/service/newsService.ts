import { api } from '@/api/axios';
import type { NewsSeen } from '@/modules/news/types/news';

/**
 * Não existe rota que liste as novidades: o conteúdo é estático e já vem no
 * bundle (`types/newsContent.ts`). O servidor guarda só o cursor de leitura.
 */
export async function getNewsSeenService(): Promise<NewsSeen> {
	const { data } = await api.get<NewsSeen>('/news/seen');
	return data;
}

export async function markNewsSeenService(): Promise<NewsSeen> {
	const { data } = await api.patch<NewsSeen>('/news/seen');
	return data;
}
