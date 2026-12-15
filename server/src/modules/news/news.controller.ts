import { Controller, Get, Patch } from '@nestjs/common';
import { UseGuards } from '@nestjs/common';
import { CurrentUser } from 'src/common/decorators/current-user.decorator';
import { Roles } from 'src/common/decorators/roles.decorator';
import { RolesGuard } from 'src/common/guards';
import { NewsService } from 'src/modules/news/news.service';
import type { NewsSeen } from 'src/modules/news/types/news.types';

/**
 * Cursor de leitura das Novidades. Aba restrita a administradores, como a de
 * Suporte — a exigência vale para a classe inteira.
 *
 * Não há rota que liste as novidades: o conteúdo é estático e já chega no
 * bundle do client. O que o servidor guarda é só até quando cada pessoa leu.
 */
@Controller('news')
@Roles('admin')
@UseGuards(RolesGuard)
export class NewsController {
	constructor(private readonly newsService: NewsService) {}

	/** Até quando o usuário já leu. Alimenta o aviso na barra lateral. */
	@Get('seen')
	async findSeen(@CurrentUser('id') userId: string): Promise<NewsSeen> {
		return { seenAt: await this.newsService.findSeenAt(userId) };
	}

	/** Zera o aviso: marca as novidades como lidas até agora. */
	@Patch('seen')
	async markSeen(@CurrentUser('id') userId: string): Promise<NewsSeen> {
		return { seenAt: await this.newsService.markSeen(userId) };
	}
}
