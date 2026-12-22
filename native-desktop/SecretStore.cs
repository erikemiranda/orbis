using System.Runtime.InteropServices;
using System.Text;
namespace MirandaDesk.Native;
// DPAPI current-user scope. No credential included in executable or stored plaintext.
internal static class SecretStore
{
    [StructLayout(LayoutKind.Sequential)] struct Blob{public int Size; public IntPtr Ptr;}
    [DllImport("crypt32.dll",SetLastError=true,CharSet=CharSet.Unicode)] static extern bool CryptProtectData(ref Blob input,string description,IntPtr entropy,IntPtr reserved,IntPtr prompt,int flags,out Blob output);
    [DllImport("crypt32.dll",SetLastError=true)] static extern bool CryptUnprotectData(ref Blob input,IntPtr description,IntPtr entropy,IntPtr reserved,IntPtr prompt,int flags,out Blob output);
    [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr data);
    static byte[] Convert(byte[] data,bool encrypt){
        if(data.Length<1||data.Length>65536)throw new InvalidOperationException("Credencial inválida.");
        IntPtr mem=Marshal.AllocHGlobal(data.Length);Blob b=new(){Size=data.Length,Ptr=mem};Blob o=default;
        try{
            Marshal.Copy(data,0,mem,data.Length);
            bool ok=encrypt?CryptProtectData(ref b,"Mirandesk native",IntPtr.Zero,IntPtr.Zero,IntPtr.Zero,1,out o):CryptUnprotectData(ref b,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero,1,out o);
            if(!ok||o.Size<1||o.Size>65536)throw new InvalidOperationException("Não foi possível proteger a sessão neste Windows.");
            byte[] output=new byte[o.Size];Marshal.Copy(o.Ptr,output,0,o.Size);return output;
        }finally{Marshal.Copy(new byte[data.Length],0,mem,data.Length);Marshal.FreeHGlobal(mem);if(o.Ptr!=IntPtr.Zero)LocalFree(o.Ptr);}
    }
    internal static byte[] Encrypt(string token)=>Convert(Encoding.UTF8.GetBytes(token),true);
    internal static string Decrypt(byte[] cipher)=>Encoding.UTF8.GetString(Convert(cipher,false));
}
