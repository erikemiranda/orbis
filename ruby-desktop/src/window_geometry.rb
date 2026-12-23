# frozen_string_literal: true
# Pure monitor geometry, including negative desktop coordinates. Screen areas
# are client/work areas so restored windows never cover taskbars or disappear.
module WorkspaceNative
  module WindowGeometry
    module_function
    def valid?(rect)
      rect.is_a?(Array)&&rect.size==4&&rect.all?{|v|v.is_a?(Integer)}&&rect[2]>0&&rect[3]>0
    end
    def contains?(area,x,y)
      x>=area[0]&&y>=area[1]&&x<area[0]+area[2]&&y<area[1]+area[3]
    end
    def overlap(a,b)
      [[a[0]+a[2],b[0]+b[2]].min-[a[0],b[0]].max,0].max * [[a[1]+a[3],b[1]+b[3]].min-[a[1],b[1]].max,0].max
    end
    def choose_area(bounds,areas)
      return nil unless valid?(bounds)&&areas.any?
      x,y,w,h=bounds;areas.find{|a|contains?(a,x+w/2,y+h/2)} || areas.max_by{|a|overlap(a,bounds)} || areas.first
    end
    def fit(bounds,areas,min_width:450,min_height:360)
      areas=areas.select{|a|valid?(a)}
      area=choose_area(bounds,areas);return nil unless area
      ax,ay,aw,ah=area;x,y,w,h=bounds
      w=w.clamp([min_width,aw].min,aw);h=h.clamp([min_height,ah].min,ah)
      [x.clamp(ax,ax+aw-w),y.clamp(ay,ay+ah-h),w,h]
    end
  end
end
