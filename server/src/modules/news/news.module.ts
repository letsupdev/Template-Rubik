import { Module } from '@nestjs/common';
import { NewsController } from 'src/modules/news/news.controller';
import { NewsService } from 'src/modules/news/news.service';

@Module({
	controllers: [NewsController],
	providers: [NewsService],
})
export class NewsModule {}
