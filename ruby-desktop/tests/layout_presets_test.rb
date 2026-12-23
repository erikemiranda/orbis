# frozen_string_literal: true
require 'tmpdir'
require_relative '../src/layout_presets'
class LayoutPresetsTest
  def assert(v);raise 'assertion failed' unless v;end
  def assert_equal(a,b);raise "expected #{a.inspect}, got #{b.inspect}" unless a==b;end
  def assert_nil(a);assert(a.nil?);end
  def assert_empty(a);assert(a.empty?);end
  def refute_includes(a,b);assert(!a.b.include?(b.b));end
  def assert_raises(klass);begin;yield;rescue klass;return;end;raise "did not raise #{klass}";end
  def with_stores
    Dir.mktmpdir do |root|
      yield root,WorkspaceNative::LayoutPresetStore.new(root,'orbis','test-access-token'),WorkspaceNative::LayoutPresetStore.new(root,'orbis','other-token')
    end
  end
  def main
    {'tree'=>{'axis'=>'x','ratio'=>0.73,'first'=>{'view'=>'tasks'},'second'=>{'view'=>'chat'}},'focus'=>'chat','room'=>'a'*32,'bounds'=>[-1200,100,800,600],'maximized'=>false}
  end
  def windows
    [{'tree'=>{'view'=>'chat'},'focus'=>'chat','room'=>'b'*32,'bounds'=>[20,30,600,500],'maximized'=>true,'monitor_reference'=>[0,0,1920,1080],'chat_draft'=>'secret','token'=>'secret token'}]
  end
  def test_roundtrip_and_named_rename_delete
    with_stores do |root,store,other|
      r=store.create('space-a','Gestão',main,windows)
      assert_equal main,r['main']
      assert_equal windows.first.slice('tree','focus','room','bounds','maximized','monitor_reference'),r['windows'][0]
      assert_equal r,store.read('space-a',r['id'])
      assert_equal [],store.list('space-b')
      assert_equal [],other.list('space-a')
      assert_nil other.read('space-a',r['id'])
      bytes=Dir.glob(File.join(root,'**','*.preset')).map{|p|File.binread(p)}.join
      refute_includes bytes,'Gestão'
      refute_includes bytes,'test-access-token'
      refute_includes bytes,'secret'
      refute_includes bytes,'chat_draft'
      refute_includes bytes,'a'*32
      store.rename('space-a',r['id'],'Criação')
      assert_equal ['Criação'],store.list('space-a').map{|p|p['name']}
      assert store.delete('space-a',r['id'])
      assert_empty store.list('space-a')
    end
  end
  def test_many_presets_and_no_duplicate_or_path_traversal
    with_stores do |_root,store,_other|
      50.times{|i|store.create('space-a',"Organização #{i}",main,[])}
      assert_equal 50,store.list('space-a').size
      assert_raises(ArgumentError){store.create('space-a','organização 1',main,[])}
      assert_nil store.read('space-a','../outside')
      assert_raises(ArgumentError){store.create('space-a',' ',main,[])}
      store.create('space-b','Organização 1',main,[])
      assert_equal 1,store.list('space-b').size
    end
  end
end

test=LayoutPresetsTest.new
test.test_roundtrip_and_named_rename_delete
test.test_many_presets_and_no_duplicate_or_path_traversal
puts "PASS preset persistence, privacy, scope, rename/delete and 50 independent named layouts"
