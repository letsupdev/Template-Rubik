import { Forbidden } from '@/pages/Forbidden';
import { News } from '@/pages/News';
import { useAuth } from '@/shared/hooks/useAuth';

/**
 * Mostra as novidades para administradores e 403 para os demais.
 * A autorização real é do backend (`RolesGuard`); isto é só UX.
 */
export function NewsGuarded() {
	const { isAdmin } = useAuth();

	return isAdmin ? <News /> : <Forbidden />;
}
