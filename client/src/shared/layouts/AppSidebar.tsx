import { useMyPermissions } from '@/modules/roles/hooks/useMyPermissions';
import { useAuth } from '@/shared/hooks/useAuth';
import { UserMenu } from '@/modules/users/components/UserMenu';
import { AppVersion } from '@/shared/components/AppVersion';
import {
	Sidebar,
	SidebarContent,
	SidebarFooter,
	SidebarGroup,
	SidebarGroupContent,
	SidebarHeader,
	SidebarMenu,
	SidebarRail,
	useSidebar,
} from '@/shared/components/ui/sidebar';
import { useUnseenNews } from '@/modules/news/hooks/useUnseenNews';
import { useUnseenResolved } from '@/modules/tickets/hooks/useUnseenResolved';
import { NavGroupItem } from '@/shared/layouts/NavGroupItem';
import { NavLinkItem } from '@/shared/layouts/NavLinkItem';
import { SidebarToggle } from '@/shared/layouts/SidebarToggle';
import { NAV_FOOTER_ITEMS, NAV_ITEMS } from '@/shared/navigation';

export function AppSidebar() {
	const { can } = useMyPermissions();
	const { isAdmin } = useAuth();
	const { isMobile, setOpenMobile } = useSidebar();
	// A rota exige admin: sem isto o refetch periódico viraria um 403 a cada
	// 30 segundos para todo usuário comum.
	const { data: unseen } = useUnseenResolved(isAdmin);
	// Mesma razão para o `isAdmin`, embora esta não tenha refetch periódico: o
	// 403 viria uma vez por carga da aplicação para todo usuário comum.
	const { count: unseenNews } = useUnseenNews(isAdmin);

	/**
	 * Aviso por item do rodapé. Lookup em vez de ternário encadeado: com duas
	 * abas avisando, a cadeia já pedia leitura em vez de consulta.
	 */
	const footerBadges: Partial<Record<string, number>> = {
		'/tickets': unseen?.count ?? 0,
		'/news': unseenNews,
	};

	/*
	 * Um item com filhos só aparece se sobrar ao menos um filho liberado. Quem
	 * manda é a permissão, não o cargo: um cargo qualquer com a tela liberada vê
	 * o grupo, e um admin sem telas não veria (o backend dá todas a ele).
	 */
	const items = NAV_ITEMS.flatMap((item) => {
		if (!item.children) {
			return [item];
		}

		const children = item.children.filter((child) => !child.module || can(child.module));

		return children.length > 0 ? [{ ...item, children }] : [];
	});

	/** O rodapé segue a mesma ideia: item `adminOnly` some para os demais. */
	const footerItems = NAV_FOOTER_ITEMS.filter((item) => !item.adminOnly || isAdmin);

	/** No mobile a sidebar é um drawer: navegar deve fechá-lo. */
	const closeOnMobile = () => {
		if (isMobile) {
			setOpenMobile(false);
		}
	};

	return (
		<Sidebar collapsible="icon">
			<SidebarHeader className="h-15 items-center justify-center">
				<SidebarToggle />
			</SidebarHeader>

			<SidebarContent>
				<SidebarGroup>
					<SidebarGroupContent>
						<SidebarMenu className="gap-1">
							{items.map((item) =>
								item.children ? (
									<NavGroupItem key={item.to} item={item} onNavigate={closeOnMobile} />
								) : (
									<NavLinkItem key={item.to} item={item} onNavigate={closeOnMobile} />
								),
							)}
						</SidebarMenu>
					</SidebarGroupContent>
				</SidebarGroup>
			</SidebarContent>

			<SidebarFooter className="border-t px-2 pt-2 pb-6 group-data-[collapsible=icon]:items-center group-data-[collapsible=icon]:px-0 group-data-[collapsible=icon]:pb-4">
				{/* Apoio (ex: "Como usar") fica fixo no fim, separado das abas de trabalho. */}
				<SidebarMenu className="gap-1 pb-2">
					{footerItems.map((item) => (
						<NavLinkItem
							key={item.to}
							item={item}
							badge={footerBadges[item.to] ?? 0}
							onNavigate={closeOnMobile}
						/>
					))}
				</SidebarMenu>

				<UserMenu />
				<AppVersion />
			</SidebarFooter>

			<SidebarRail />
		</Sidebar>
	);
}
