import { useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import { Eye, EyeOff } from 'lucide-react';
import { useAuth } from '../contexts/useAuth';
import { getAuthReturnPath } from '../lib/authRedirect';

const isValidPhoneNumber = (value) => /^\d{10}$/.test(value.trim());
const nextPhoneValue = (value, currentValue) => (
  /^\d{0,10}$/.test(value) ? value : currentValue
);

const Register = () => {
  const [name, setName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [phone, setPhone] = useState('');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);
  
  const { register } = useAuth();
  const [searchParams] = useSearchParams();
  const nextPath = getAuthReturnPath(searchParams.get('next'));
  const loginLink = nextPath !== '/' ? `/login?next=${encodeURIComponent(nextPath)}` : '/login';

  const handleSubmit = async (e) => {
    e.preventDefault();
    setError('');
    
    if (password.length < 6) {
      return setError('Password must be at least 6 characters');
    }

    if (!phone.trim()) {
      return setError('Phone number is required');
    }

    if (!isValidPhoneNumber(phone)) {
      return setError('Phone number must be exactly 10 digits');
    }

    setLoading(true);

    const result = await register(name, email, password, phone.trim());
    
    if (!result.success) {
      setError(result.error || 'Failed to register');
      setLoading(false);
    }
  };

  return (
    <div className="flex justify-center items-center" style={{ minHeight: '80vh', padding: '2rem 0' }}>
      <div className="glass-panel animate-fade-in" style={{ width: '100%', maxWidth: '480px' }}>
        <div className="text-center" style={{ marginBottom: '2rem' }}>
          <h1 className="text-title heading-gradient">Join Tripsplit</h1>
          <p className="text-subtitle">Create an account to start splitting expenses</p>
        </div>

        {error && <div className="error-text text-center">{error}</div>}

        <form onSubmit={handleSubmit}>
          <div className="form-group">
            <label>Full Name</label>
            <input 
              type="text" 
              required 
              value={name}
              onChange={(e) => setName(e.target.value)}
              placeholder="John Doe"
            />
          </div>

          <div className="form-group">
            <label>Email Address</label>
            <input 
              type="email" 
              required 
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="you@example.com"
            />
          </div>
          
          <div className="form-group">
            <label>Phone Number</label>
            <input 
              type="tel" 
              required
              inputMode="numeric"
              pattern="\d{10}"
              maxLength={10}
              value={phone}
              onChange={(e) => setPhone((current) => nextPhoneValue(e.target.value, current))}
              placeholder="9876543210"
            />
          </div>

          <div className="form-group">
            <label htmlFor="register-password">Password</label>
            <div className="register-password-field">
              <input
                id="register-password"
                name="password"
                type={showPassword ? 'text' : 'password'}
                autoComplete="new-password"
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="At least 6 characters"
              />
              <button
                type="button"
                className="btn btn-ghost register-password-toggle"
                aria-label={showPassword ? 'Hide password' : 'Show password'}
                aria-controls="register-password"
                onClick={() => setShowPassword((visible) => !visible)}
              >
                {showPassword ? <EyeOff size={18} aria-hidden="true" /> : <Eye size={18} aria-hidden="true" />}
              </button>
            </div>
          </div>

          <button 
            type="submit" 
            className="btn btn-primary" 
            style={{ width: '100%', marginTop: '1rem' }}
            disabled={loading}
          >
            {loading ? 'Creating account...' : 'Create Account'}
          </button>
        </form>

        <div className="text-center" style={{ marginTop: '1.5rem', color: 'var(--text-secondary)', fontSize: '0.9rem' }}>
          Already have an account? <Link to={loginLink} style={{ color: 'var(--primary-color)', textDecoration: 'none', fontWeight: '500' }}>Sign in</Link>
        </div>
      </div>
    </div>
  );
};

export default Register;
