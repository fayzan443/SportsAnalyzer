export const metadata = { title: 'EkkoU Admin', description: 'EkkoU coaching platform administration' };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body style={{ margin: 0, fontFamily: 'Inter, system-ui, sans-serif', background: '#F8F9FA' }}>
        {children}
      </body>
    </html>
  );
}
