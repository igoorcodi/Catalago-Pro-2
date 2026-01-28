
// Fixed: Added missing React hooks and application-specific imports
import React, { useState, useEffect, useCallback } from 'react';
import { AppView, User, Product, Catalog, Quotation, ShowcaseOrder, Company, Customer, PaymentMethod, Category } from './types';
import { supabase } from './supabase';
import Auth from './components/Auth';
import Dashboard from './components/Dashboard';
import PublicCatalogView from './components/PublicCatalogView';

// Fixed: Defined App as a functional component that returns a valid ReactNode to fix assignability errors
const App: React.FC = () => {
  // Fixed: Added state hooks to manage application view and user session
  const [view, setView] = useState<AppView>('login');
  const [isInitializing, setIsInitializing] = useState(true);
  const [user, setUser] = useState<User | null>(null);
  
  // States for shared data across views
  const [products] = useState<Product[]>([]);
  const [categories] = useState<Category[]>([]);
  const [catalogs] = useState<Catalog[]>([]);
  const [quotations] = useState<Quotation[]>([]);
  const [showcaseOrders] = useState<ShowcaseOrder[]>([]);
  const [company] = useState<Company | null>(null);
  const [customers] = useState<Customer[]>([]);
  const [paymentMethods] = useState<PaymentMethod[]>([]);

  // Fixed: Wrapped forceLogout in useCallback to prevent unnecessary effect re-runs
  const forceLogout = useCallback(async () => {
    // Fixed: Accessed supabase client correctly
    await supabase.auth.signOut();
    localStorage.removeItem('catalog_pro_session');
    setUser(null);
    setView('login');
  }, []);

  // Fixed: Implemented initialization logic to check for existing Supabase session and routing
  useEffect(() => {
    const initialize = async () => {
      try {
        // Fixed: Checked session status using the initialized supabase client
        const { data: { session } } = await supabase.auth.getSession();
        
        if (session) {
          // Fixed: Fetched profile from the users table based on auth_id
          const { data: profile } = await supabase
            .from('users')
            .select('*')
            .eq('auth_id', session.user.id)
            .single();
            
          if (profile) {
            setUser(profile);
            const params = new URLSearchParams(window.location.search);
            if (params.get('c')) setView('public-catalog');
            else setView('dashboard');
          } else {
            setView('login');
          }
        } else {
          const params = new URLSearchParams(window.location.search);
          if (params.get('c')) setView('public-catalog');
          else setView('login');
        }
      } catch (err) {
        setView('login');
      } finally {
        setIsInitializing(false);
      }
    };

    initialize();

    // Fixed: Setup auth state change listener to handle logouts automatically
    const { data: { subscription } } = supabase.auth.onAuthStateChange((_event, session) => {
      if (!session) forceLogout();
    });

    return () => subscription.unsubscribe();
  }, [forceLogout]);

  // Fixed: Added initialization guard to prevent rendering incomplete views
  if (isInitializing) {
    return (
      <div className="flex items-center justify-center min-h-screen bg-white">
        <div className="animate-spin rounded-full h-12 w-12 border-t-2 border-b-2 border-indigo-500"></div>
      </div>
    );
  }

  // Fixed: Implemented routing logic to render appropriate views based on application state
  return (
    <div className="min-h-screen bg-slate-50">
      {view === 'login' || view === 'register' ? (
        <Auth 
          view={view} 
          setView={setView} 
          onLogin={(profile) => { setUser(profile); setView('dashboard'); }} 
        />
      ) : view === 'public-catalog' ? (
        <PublicCatalogView 
          catalog={null} 
          products={products} 
          categories={categories}
          company={company}
          paymentMethods={paymentMethods}
        />
      ) : (
        <Dashboard 
          products={products} 
          catalogs={catalogs} 
          quotations={quotations} 
          showcaseOrders={showcaseOrders} 
        />
      )}
    </div>
  );
};

// Fixed: Added default export for App to satisfy module resolution
export default App;
