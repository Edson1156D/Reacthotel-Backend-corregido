import { useState, useContext } from 'react';
import { AuthContext } from '../context/AuthContext';
import { useNavigate } from 'react-router-dom';
import toast from 'react-hot-toast';

export default function Login() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [isLoading, setIsLoading] = useState(false);
  const { login } = useContext(AuthContext);
  const navigate = useNavigate();

  const handleSubmit = async (e) => {
    e.preventDefault();
    setIsLoading(true);
    
    const success = await login(email, password);
    
    if (success) {
      toast.success('¡Bienvenido al sistema!');
      navigate('/');
    } else {
      toast.error('Credenciales incorrectas. Intenta nuevamente.');
      setIsLoading(false);
    }
  };

  return (
    <div className="login-screen">
      <section className="login-brand-panel">
        <div className="login-brand">
          <span className="login-brand-mark">H</span>
          <span className="login-brand-copy">
            <strong>Hotel Admin</strong>
            <small>GESTIÓN HOTELERA</small>
          </span>
        </div>

        <div className="login-brand-message">
          <p className="login-kicker">PLATAFORMA DE OPERACIÓN</p>
          <h1>La gestión de tu hotel, en un solo lugar.</h1>
          <p>Coordina huéspedes, reservas y habitaciones desde una experiencia clara y sencilla.</p>
        </div>

        <div className="login-brand-footer">
          <span>OPERACIONES · RESERVAS · ESTADÍAS</span>
          <span>© 2026 Hotel Admin</span>
        </div>
      </section>

      <section className="login-form-panel">
        <div className="login-card">
          <div className="login-card-heading">
            <span className="login-mobile-mark">H</span>
            <p className="login-kicker">BIENVENIDO DE NUEVO</p>
            <h2>Inicia sesión</h2>
            <p>Accede a tu panel de administración.</p>
          </div>

          <form onSubmit={handleSubmit} className="login-form">
            <div>
              <label htmlFor="login-email">Correo electrónico</label>
              <input
                id="login-email"
                type="email"
                required
                autoComplete="username"
                placeholder="ejemplo@hotel.com"
                className="login-input"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
              />
            </div>

            <div>
              <label htmlFor="login-password">Contraseña</label>
              <input
                id="login-password"
                type="password"
                required
                autoComplete="current-password"
                placeholder="••••••••"
                className="login-input"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
              />
            </div>

            <button type="submit" disabled={isLoading} className="login-submit">
              {isLoading ? 'Iniciando sesión...' : 'Ingresar al sistema'}
            </button>
          </form>

          <p className="login-copyright">Sistema de Gestión Hotelera · 2026</p>
        </div>
      </section>
    </div>
  );
}