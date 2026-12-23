# frozen_string_literal: true
require 'rbconfig'
require 'fiddle'
require 'securerandom'

# Explicit HWND relaunch identity for native Ruby child processes. The shortcut
# identity matches the process ID; pinning should target the branded launcher,
# never its internal rubyw.exe host. No registry or existing pin modifications.
module WorkspaceNative
  module WindowsTaskbar
    extend self
    IDS={'Orbis'=>'ErikeMiranda.Orbis.Ruby','Mirandesk'=>'ErikeMiranda.Mirandesk.Ruby'}.freeze
    # PKEY_AppUserModel_* and IID_IPropertyStore from Windows SDK propkey/propsys.
    PKEY_APPUSERMODEL=[0x9f4c2855,0x9f79,0x4b39].pack('L<S<S<')+[0xa8,0xd0,0xe1,0xd4,0x2d,0xe1,0xd5,0xf3].pack('C*')
    IID_PROPERTY_STORE=[0x886d8eeb,0x8cf2,0x4446].pack('L<S<S<')+[0x8d,0x02,0xcd,0xba,0x1d,0xbd,0xcf,0x99].pack('C*')
    PROPERTY_IDS=[2,3,4,5].freeze
    PTR=Fiddle::SIZEOF_VOIDP
    VP=Fiddle::TYPE_VOIDP
    INT=Fiddle::TYPE_INT
    def windows?;RbConfig::CONFIG['host_os'].match?(/mingw|mswin/);end
    def wide(s);s.encode('UTF-16LE').b+"\0\0";end
    def fn(lib,name,params,result=INT)
      @dlls||={}
      @dlls[lib]||=Fiddle.dlopen(lib+'.dll')
      Fiddle::Function.new(@dlls[lib][name],params,result)
    end
    def process_identity(brand)
      return false unless windows?&&IDS.key?(brand)
      id=wide(IDS.fetch(brand))
      fn('shell32','SetCurrentProcessExplicitAppUserModelID',[VP]).call(Fiddle::Pointer[id])>=0
    rescue StandardError=>e
      warn "Taskbar process identity unavailable: #{e.class}" if ENV['DOCK_TRACE']
      false
    end
    def properties(brand,root)
      launcher=File.expand_path(File.join(root,brand+'.exe')).tr('/','\\')
      # The launcher has a real string-table display name resource ID 1000
      # and verified icon-group resource ID 2 (negative resource notation).
      {2=>%Q{"#{launcher}"},3=>launcher+',-2',4=>'@'+launcher+',-1000',5=>IDS.fetch(brand)}
    end
    def owned_hwnd?(hwnd)
      return false if !hwnd||hwnd.to_i==0
      pid=[0].pack('L')
      fn('user32','GetWindowThreadProcessId',[VP,VP]).call(hwnd,Fiddle::Pointer[pid])!=0&&pid.unpack1('L')==Process.pid
    end
    def hwnd_for(window)
      # wxRuby releases do not consistently expose wxWindow::GetHandle.
      # A randomized, hidden HWND title resolves only OUR frame (PID checked).
      if window.respond_to?(:get_handle)
        raw=window.get_handle
        return raw.to_i if raw.respond_to?(:to_i)&&owned_hwnd?(raw.to_i)
      end
      return nil if window.is_shown
      title=window.get_title
      begin
        marker=wide("workspace-native-#{Process.pid}-#{SecureRandom.hex(16)}")
        window.set_title(marker.dup.force_encoding('UTF-16LE').encode('UTF-8').delete_suffix("\0"))
        hwnd=fn('user32','FindWindowW',[VP,VP],VP).call(0,Fiddle::Pointer[marker])
        owned_hwnd?(hwnd) ? hwnd.to_i : nil
      ensure
        window.set_title(title)
      end
    end
    def with_store(hwnd)
      return false unless owned_hwnd?(hwnd)
      initialized=fn('ole32','CoInitializeEx',[VP,INT]).call(0,2)
      return false if initialized<0&&initialized!= -2147417850 # RPC_E_CHANGED_MODE: already initialized differently
      store=nil;release=nil
      begin
        output="\0"*PTR
        hr=fn('shell32','SHGetPropertyStoreForWindow',[VP,VP,VP]).call(hwnd,Fiddle::Pointer[IID_PROPERTY_STORE],Fiddle::Pointer[output])
        return false if hr<0
        address=output.unpack1('J')
        return false if address==0
        store=Fiddle::Pointer.new(address)
        vtable=Fiddle::Pointer.new(store[0,PTR].unpack1('J'))
        release=Fiddle::Function.new(vtable[2*PTR,PTR].unpack1('J'),[VP],INT)
        set=Fiddle::Function.new(vtable[6*PTR,PTR].unpack1('J'),[VP,VP,VP],INT)
        yield store,set
      ensure
        release.call(store) if release&&store
        fn('ole32','CoUninitialize',[],Fiddle::TYPE_VOID).call if initialized>=0
      end
    end
    def set_property(store,set,id,value)
      key=PKEY_APPUSERMODEL+[id].pack('L<')
      # PROPVARIANT: vt and reserved WORDs, pointer at offset 8. The
      # IPropertyStore SetValue input is copied synchronously by the store.
      # The UTF-16 buffer is Ruby-owned, so no PropVariantClear on it.
      pv="\0"*(PTR==8 ? 24 : 16)
      if value
        str=wide(value);buffer=Fiddle::Pointer[str]
        pv[0,2]=[31].pack('S<') # VT_LPWSTR
        pv[8,PTR]=[buffer.to_i].pack('J')
      end
      set.call(store,Fiddle::Pointer[key],Fiddle::Pointer[pv])>=0
    end
    def apply(window,brand,root:ENV['ORBIS_APP_ROOT']||File.dirname(__FILE__))
      return false unless windows?&&IDS.key?(brand)&&File.file?(File.join(root,brand+'.exe'))
      hwnd=hwnd_for(window);return false unless hwnd
      ok=with_store(hwnd) do |store,set|
        success=properties(brand,root).all?{|id,value|set_property(store,set,id,value)}
        # ID goes last. Roll back all window-local properties on partial failure.
        PROPERTY_IDS.reverse_each{|id|set_property(store,set,id,nil)} unless success
        success
      end
      window.instance_variable_set(:@taskbar_hwnd,hwnd) if ok
      warn "#{brand} taskbar window identity #{ok ? 'applied' : 'unavailable'}" if ENV['DOCK_TRACE']
      ok
    rescue StandardError=>e
      warn "Taskbar window identity unavailable: #{e.class}" if ENV['DOCK_TRACE']
      false
    end
    def clear(window)
      hwnd=window.instance_variable_get(:@taskbar_hwnd)
      return false unless windows?&&hwnd
      window.instance_variable_set(:@taskbar_hwnd,nil)
      with_store(hwnd){|store,set| PROPERTY_IDS.reverse_each{|id|set_property(store,set,id,nil)};true}
    rescue StandardError
      false
    end
  end
end
