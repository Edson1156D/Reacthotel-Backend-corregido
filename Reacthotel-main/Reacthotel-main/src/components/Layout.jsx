import { useContext } from 'react';
import { NavLink, Outlet, useLocation } from 'react-router-dom';
import { AuthContext } from '../context/AuthContext';

const menuItems = [
    { path: '/clientes', label: 'Clientes', icon: 'CL' },
    { path: '/usuarios', label: 'Usuarios', icon: 'US' },
    { path: '/tipos-habitacion', label: 'Tipos de habitación', icon: 'TH' },
    { path: '/habitaciones', label: 'Habitaciones', icon: 'HA' },
    { path: '/reservas', label: 'Reservas', icon: 'RE' },
    { path: '/facturas', label: 'Facturas', icon: 'FA' },
    { path: '/mantenimientos', label: 'Mantenimiento', icon: 'MT' },
];

export default function Layout() {
    const { logout } = useContext(AuthContext);
    const location = useLocation();
    const activeItem = menuItems.find((item) => item.path === location.pathname) || menuItems[0];

    return (
        <div className="dashboard-shell">
            <aside className="dashboard-sidebar">
                <NavLink to="/clientes" className="dashboard-brand" aria-label="Hotel Admin, ir a clientes">
                    <span className="dashboard-brand-mark">H</span>
                    <span className="dashboard-brand-copy">
                        <strong>Hotel Admin</strong>
                        <small>GESTIÓN HOTELERA</small>
                    </span>
                </NavLink>

                <div className="dashboard-nav-label">MENÚ PRINCIPAL</div>
                <nav className="dashboard-nav" aria-label="Navegación principal">
                    {menuItems.map((item) => (
                        <NavLink
                            key={item.path}
                            to={item.path}
                            className={({ isActive }) => `dashboard-nav-link${isActive ? ' is-active' : ''}`}
                        >
                            <span className="dashboard-nav-icon" aria-hidden="true">{item.icon}</span>
                            <span>{item.label}</span>
                        </NavLink>
                    ))}
                </nav>

                <div className="dashboard-sidebar-footer">
                    <div className="dashboard-profile">
                        <span className="dashboard-profile-avatar">HA</span>
                        <span className="dashboard-profile-copy">
                            <strong>Administración</strong>
                            <small>Acceso protegido</small>
                        </span>
                    </div>
                    <button type="button" className="dashboard-logout" onClick={logout}>
                        <span aria-hidden="true">↪</span>
                        Cerrar sesión
                    </button>
                </div>
            </aside>

            <div className="dashboard-main">
                <header className="dashboard-topbar">
                    <div>
                        <span className="dashboard-topbar-eyebrow">HOTEL ADMIN / OPERACIÓN</span>
                        <strong>{activeItem.label}</strong>
                    </div>
                    <span className="dashboard-topbar-badge">
                        <span aria-hidden="true" />
                        Panel administrativo
                    </span>
                </header>
                <main className="dashboard-content">
                    <Outlet />
                </main>
            </div>
        </div>
    );
}
