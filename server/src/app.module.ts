import { Module } from '@nestjs/common';
import { APP_FILTER, APP_GUARD, APP_INTERCEPTOR } from '@nestjs/core';
import { ScheduleModule } from '@nestjs/schedule';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import type { Request } from 'express';
import { LoggerModule } from 'nestjs-pino';
import { AllExceptionsFilter } from 'src/common/filters/all-exceptions.filter';
import { AuthGuard } from 'src/common/guards/auth.guard';
import { AuditInterceptor } from 'src/common/interceptors/audit.interceptor';
import { LoggingInterceptor } from 'src/common/interceptors/logging.interceptor';
import { clientIp } from 'src/common/utils';
import { loggerConfig } from 'src/config/logger.config';
import { DbModule } from 'src/db/db.module';
import { AuditModule } from 'src/modules/audit/audit.module';
import { AuthModule } from 'src/modules/auth/auth.module';
import { HealthModule } from 'src/modules/health/health.module';
import { NewsModule } from 'src/modules/news/news.module';
import { NotificationsModule } from 'src/modules/notifications/notifications.module';
import { RolesModule } from 'src/modules/roles/roles.module';
import { TicketsModule } from 'src/modules/tickets/tickets.module';
import { UsersModule } from 'src/modules/users/users.module';

const THROTTLE_TTL_MS = 60_000;
const THROTTLE_LIMIT = 100;

@Module({
	imports: [
		LoggerModule.forRoot(loggerConfig),
		// Sem `getTracker`, o limite usa o IP da conexão, que em produção é o do
		// Traefik: um limite só para todos os usuários (licoes.md, L9).
		ThrottlerModule.forRoot({
			throttlers: [{ ttl: THROTTLE_TTL_MS, limit: THROTTLE_LIMIT }],
			getTracker: (_req, context) => clientIp(context.switchToHttp().getRequest<Request>()) ?? '',
		}),
		// Agenda os jobs decorados com `@Cron`. Hoje só a limpeza de chamados.
		ScheduleModule.forRoot(),
		DbModule,
		AuditModule,
		AuthModule,
		UsersModule,
		RolesModule,
		NotificationsModule,
		TicketsModule,
		NewsModule,
		HealthModule,
	],
	providers: [
		{ provide: APP_GUARD, useClass: ThrottlerGuard },
		{ provide: APP_GUARD, useClass: AuthGuard },
		{ provide: APP_FILTER, useClass: AllExceptionsFilter },
		{ provide: APP_INTERCEPTOR, useClass: LoggingInterceptor },
		{ provide: APP_INTERCEPTOR, useClass: AuditInterceptor },
	],
})
export class AppModule {}
