# frozen_string_literal: true
# 시군구 물때표 · 갯벌체험 · 해루질 · 낚시 물때 페이지 (TideGenerator 다음에 실행)
require 'cgi'

module Jekyll
  class TideAreaPage < PageWithoutAFile
    def initialize(site, dir, title, desc, body, side, crumbs)
      super(site, site.source, dir, 'index.html')
      self.content = body
      self.data = { 'layout' => 'area', 'title' => title, 'description' => desc[0, 155], 'side' => side, 'crumbs' => crumbs }
    end
  end

  class TideAreaGenerator < Generator
    safe true
    priority :low

    ACTS = {
      'mudflat' => '갯벌체험 시간',
      'haeruji' => '해루질 물때',
      'fishing' => '낚시 물때'
    }.freeze

    AD = '<div class="ad-slot">{% include ad.html %}</div>'

    def generate(site)
      official = site.data['tide_spots'] || []
      return if official.empty?

      spots = official.map { |s| light(s, s['tideDays'].find { |d| d['isToday'] } || s['tideDays'].first, false) }
      spots += (site.data['extended_spots'] || []).map { |s| light(s, { 'events' => s['todayEvents'] }, true) }
      spots.reject! { |s| s['city'].to_s.strip.empty? || s['events'].to_a.empty? }

      @site = site
      @today = site.config['today_label'].to_s
      areas = spots.group_by { |s| [s['regionSlug'], s['city']] }.map { |(rs, city), list| build_area(rs, city, list, official) }
      areas.sort_by! { |a| [a[:region], a[:city]] }
      @areas = areas

      areas.each { |a| area_pages(a) }
      index_page(areas)
      activity_index(areas)
      link_existing(areas)
      Jekyll.logger.info 'TideAreaGenerator:', "시군구 #{areas.size}곳 · 활동 페이지 #{areas.sum { |a| a[:acts].size }}개"
    end

    private

    def light(s, day, interpolated)
      { 'slug' => s['slug'], 'name' => s['spotName'], 'region' => s['region'], 'regionSlug' => s['regionSlug'],
        'city' => s['city'], 'lat' => s['lat'].to_f, 'lot' => s['lot'].to_f, 'events' => day['events'],
        'interpolated' => interpolated }
    end

    def h(s)
      CGI.escapeHTML(s.to_s)
    end

    def short_name(region, city)
      return region if city =~ /(광역시|특별시)\z/
      return city[0..-2] if city =~ /(시|군)\z/ && city.length >= 3

      "#{region} #{city}"
    end

    def build_area(region_slug, city, list, official)
      lat = list.sum { |s| s['lat'] } / list.size
      lot = list.sum { |s| s['lot'] } / list.size
      base = official.min_by { |o| (o['lat'].to_f - lat)**2 + (o['lot'].to_f - lot)**2 }
      max_range = base['tideDays'].map { |d| range_of(d['events']) }.max.to_i
      acts = max_range >= 300 ? %w[mudflat haeruji fishing] : %w[fishing]
      region = list.first['region']
      { slug: "#{region_slug}-#{city.gsub(/\s+/, '')}", region: region, region_slug: region_slug, city: city,
        short: short_name(region, city), list: list.sort_by { |s| s['name'] }, base: base, acts: acts, lat: lat, lot: lot }
    end

    def range_of(events)
      v = events.to_a.map { |e| e['val'].to_i }
      v.empty? ? 0 : v.max - v.min
    end

    def minutes(t)
      hh, mm = t.split(':').map(&:to_i)
      hh * 60 + mm
    end

    def clock(m)
      m %= 1440
      format('%02d:%02d', m / 60, m % 60)
    end

    def day_label(d)
      mm, dd = d['dateLabel'].split('/').map(&:to_i)
      "#{mm}월 #{dd}일(#{d['dow'].to_s[0]})"
    end

    def times(events, type)
      t = events.select { |e| e['type'] == type }.map { |e| e['time'] }
      t.empty? ? '-' : t.join(' · ')
    end

    def table(head, rows)
      "<div class=\"tide-table-wrap\"><table class=\"tide-table\"><thead><tr>#{head.map { |x| "<th>#{x}</th>" }.join}</tr></thead>" \
        "<tbody>#{rows.map { |r| "<tr>#{r.map { |c| "<td>#{c}</td>" }.join}</tr>" }.join}</tbody></table></div>"
    end

    def card(title, inner)
      "<div class=\"card\"><h2>#{h(title)}</h2>#{inner}</div>"
    end

    def grid(links)
      "<div class=\"related-grid\">#{links.map { |u, t| "<a href=\"#{u}\" class=\"related-card\"><span class=\"related-icon\">🌊</span><span class=\"related-name\">#{h(t)}</span></a>" }.join}</div>"
    end

    def faq(pairs)
      card('자주 묻는 질문', pairs.map { |q, a| "<details><summary>#{h(q)}</summary><p>#{h(a)}</p></details>" }.join)
    end

    def nearest_areas(a, act = nil)
      @areas.reject { |o| o[:slug] == a[:slug] || (act && !o[:acts].include?(act)) }
            .sort_by { |o| (o[:lat] - a[:lat])**2 + (o[:lot] - a[:lot])**2 }.first(8)
    end

    def head_html(title, sub, lead)
      "<div class=\"section\" style=\"padding:16px 0 0;\"><h1 class=\"section-title\">#{h(title)}</h1>" \
        "<div class=\"section-desc\">#{h(sub)}</div></div><p class=\"today-summary\">#{h(lead)}</p>"
    end

    def add(dir, title, desc, body, side, crumbs)
      @site.pages << TideAreaPage.new(@site, dir, title, desc, body, side, crumbs)
    end

    def spot_links(a)
      a[:list].first(12).map { |s| ["/spot/#{s['slug']}/", "#{s['name']} 물때표"] }
    end

    def week_rows(a)
      a[:base]['tideDays'].map { |d| [h(day_label(d)), times(d['events'], 'high'), times(d['events'], 'low'), "#{range_of(d['events'])}cm"] }
    end

    def area_pages(a)
      base = a[:base]
      today = base['tideDays'].find { |d| d['isToday'] } || base['tideDays'].first
      url = "/area/#{a[:slug]}/"
      crumbs = [['/area/', '시군구별 물때표'], [nil, "#{a[:short]} 물때표"]]
      lead = "#{@today} #{a[:region]} #{a[:city]} 인근 기준 관측소(#{base['spotName']})의 만조는 #{times(today['events'], 'high')}, " \
             "간조는 #{times(today['events'], 'low')}이며 조차는 #{range_of(today['events'])}cm입니다. #{a[:city]}의 #{a[:list].size}개 지점을 아래에서 비교할 수 있습니다."
      rows = a[:list].map do |s|
        ["<a href=\"/spot/#{s['slug']}/\">#{h(s['name'])}</a>#{s['interpolated'] ? '<small> 추정</small>' : ''}",
         times(s['events'], 'high'), times(s['events'], 'low'), "#{range_of(s['events'])}cm"]
      end
      body = head_html("🌊 #{a[:short]} 물때표 #{@today}", "#{a[:region]} #{a[:city]} · #{a[:list].size}개 지점", lead)
      body += card("#{a[:short]} 활동별 물때", grid(a[:acts].map { |k| ["#{url}#{k}/", "#{a[:short]} #{ACTS[k]}"] }))
      body += AD
      body += card("#{a[:short]} 지점별 오늘 만조·간조", table(%w[지점 만조 간조 조차], rows))
      body += card("#{a[:short]} 8일 물때표 (#{base['spotName']} 관측소 예보)", table(%w[날짜 만조 간조 조차], week_rows(a)))
      body += card('가까운 지역 물때표', grid(nearest_areas(a).map { |o| ["/area/#{o[:slug]}/", "#{o[:short]} 물때표"] }))
      body += faq([
                    ["#{a[:short]} 물때표는 어느 관측소 기준인가요?", "#{a[:city]}에서 가장 가까운 공식 관측소인 #{base['spotName']}의 조석예보입니다. 지점별 표의 '추정' 표시는 보정 계산한 값입니다."],
                    ['조차가 크면 무엇이 달라지나요?', '만조와 간조의 높이 차이가 클수록 물이 빠르게 들고 나며 갯벌이 더 넓게 드러납니다.'],
                    ['예보와 실제 물높이가 다를 수 있나요?', '바람·기압·너울에 따라 실제 시각과 높이가 달라질 수 있으니 여유 있게 움직이세요.']
                  ])
      add("area/#{a[:slug]}", "#{a[:short]} 물때표 #{@today} 만조·간조 시간 | 우아물때", lead, body, spot_links(a), crumbs)
      a[:acts].each { |k| activity_page(a, k) }
    end

    def windows(a, kind)
      out = []
      a[:base]['tideDays'].each do |d|
        d['events'].each do |e|
          m = minutes(e['time'])
          case kind
          when 'mudflat'
            next unless e['type'] == 'low' && m >= 7 * 60 && m <= 18 * 60

            out << [h(day_label(d)), e['time'], "#{e['val']}cm", "#{clock(m - 120)} ~ #{clock(m + 60)}"]
          when 'haeruji'
            next unless e['type'] == 'low' && (m >= 19 * 60 || m <= 5 * 60)

            out << [h(day_label(d)), e['time'], "#{e['val']}cm", "#{clock(m - 120)} ~ #{clock(m + 30)}"]
          else
            next unless m >= 4 * 60 && m <= 20 * 60

            type = e['type'] == 'high' ? '만조(들물 끝)' : '간조(날물 끝)'
            out << [h(day_label(d)), "#{type} #{e['time']}", "#{e['val']}cm", "#{clock(m - 120)} ~ #{clock(m + 120)}"]
          end
        end
      end
      out
    end

    def activity_text(kind, a)
      case kind
      when 'mudflat'
        { icon: '🦀', sub: '낮 시간(07~18시) 간조 기준', head: %w[날짜 간조 조위 권장\ 시간],
          how: '낮에 간조가 드는 날을 고르고, 간조 2시간 전쯤 들어가 간조 후 1시간 안에 나오는 일정이 안전합니다. 체험마을은 입장 시간과 요금을 따로 정해 두므로 운영 시간을 먼저 확인하세요.',
          tips: ['장화나 아쿠아슈즈, 갈아입을 옷, 마실 물을 챙기세요.', '조개 채취는 마을 어장에서 금지되거나 유료인 곳이 많습니다. 안내판을 확인하세요.', '안개가 끼거나 물길이 차기 시작하면 바로 나오세요.'] }
      when 'haeruji'
        { icon: '🔦', sub: '야간(19~05시) 간조 기준', head: %w[날짜 간조 조위 권장\ 시간],
          how: '야간 해루질은 밀물이 시작되면 방향을 잃기 쉽습니다. 간조 시각에 알람을 맞추고 간조 직후에는 돌아 나오기 시작하세요. 구명조끼와 방수 랜턴, 휴대전화를 지니고 혼자 가지 마세요.',
          tips: ['비어업인이 쓸 수 있는 도구와 채취 가능한 어종·구역은 법과 지자체 조례로 제한됩니다.', '마을 어장과 양식장에서의 채취는 처벌 대상이 될 수 있습니다.', '해경의 출입 통제 구역과 기상특보를 확인하세요.'] }
      else
        { icon: '🎣', sub: '04~20시 만조·간조 전후 2시간', head: %w[날짜 기준\ 시각 조위 입질\ 노려볼\ 시간],
          how: '물이 움직이는 만조·간조 전후에 조류가 살아나는 경우가 많아 이 시간대를 중심으로 일정을 짭니다. 조차가 큰 날은 물살이 세지므로 무거운 채비가 필요할 수 있습니다.',
          tips: ['갯바위와 방파제에서는 너울과 만조 수위를 먼저 확인하고 구명조끼를 입으세요.', '낚시 금지 구역과 금어기·금지 체장을 확인하세요.', "#{a[:city]} 출조 전에는 풍속과 파고 예보를 함께 보세요."] }
      end
    end

    def activity_page(a, kind)
      info = activity_text(kind, a)
      rows = windows(a, kind)
      label = ACTS[kind]
      base = a[:base]
      lead = if rows.empty?
               "앞으로 8일 동안 #{base['spotName']} 관측소 기준으로 조건에 맞는 시간이 없습니다. 아래 8일 물때표를 확인하세요."
             else
               first = rows.first
               "#{a[:short]} #{label}: #{base['spotName']} 관측소 예보 기준 가장 가까운 시간은 #{first[0]} #{first[3]}(#{first[1]}, #{first[2]})이며, 8일 동안 #{rows.size}번 있습니다."
             end
      body = head_html("#{info[:icon]} #{a[:short]} #{label} #{@today}", "#{a[:region]} #{a[:city]} · #{info[:sub]}", lead)
      body += card("#{a[:short]} 8일 #{label}", rows.empty? ? '<p>해당하는 시간이 없습니다.</p>' : table(info[:head], rows))
      body += AD
      body += card("#{label} 보는 법", "<p style=\"line-height:1.8;\">#{h(info[:how])}</p><ul>#{info[:tips].map { |t| "<li>#{h(t)}</li>" }.join}</ul>")
      body += card("#{a[:short]} 8일 물때표", table(%w[날짜 만조 간조 조차], week_rows(a)))
      others = (a[:acts] - [kind]).map { |k| ["/area/#{a[:slug]}/#{k}/", "#{a[:short]} #{ACTS[k]}"] }
      others << ["/area/#{a[:slug]}/", "#{a[:short]} 물때표"]
      body += card("#{a[:short]} 다른 물때 정보", grid(others))
      body += card("가까운 지역 #{label}", grid(nearest_areas(a, kind).map { |o| ["/area/#{o[:slug]}/#{kind}/", "#{o[:short]} #{label}"] }))
      add("area/#{a[:slug]}/#{kind}", "#{a[:short]} #{label} #{@today} | 우아물때", lead, body, spot_links(a),
          [['/area/', '시군구별 물때표'], ["/area/#{a[:slug]}/", "#{a[:short]} 물때표"], [nil, label]])
    end

    def index_page(areas)
      lead = "#{areas.size}개 시·군·구의 물때표입니다. 지역을 고르면 지점별 만조·간조 시간과 8일 예보, 갯벌체험·해루질·낚시 물때를 볼 수 있습니다."
      body = head_html("🗺️ 시군구별 물때표 #{@today}", '지역을 선택하세요', lead)
      body += grid(ACTS.map { |k, v| ["/activity/#{k}/", "전국 #{v}"] }) + AD
      areas.group_by { |a| a[:region] }.each do |region, list|
        body += card("#{region} 물때표", grid(list.map { |a| ["/area/#{a[:slug]}/", "#{a[:short]} 물때표"] }))
      end
      add('area', "시군구별 물때표 #{@today} | 우아물때", lead, body, [], [[nil, '시군구별 물때표']])
    end

    def activity_index(areas)
      ACTS.each do |kind, label|
        list = areas.select { |a| a[:acts].include?(kind) }
        lead = "#{list.size}개 지역의 #{label}입니다. 지역을 고르면 앞으로 8일의 시간대를 볼 수 있습니다."
        body = head_html("전국 #{label} #{@today}", '지역을 선택하세요', lead) + AD
        list.group_by { |a| a[:region] }.each do |region, l|
          body += card("#{region} #{label}", grid(l.map { |a| ["/area/#{a[:slug]}/#{kind}/", "#{a[:short]} #{label}"] }))
        end
        add("activity/#{kind}", "전국 #{label} #{@today} 지역별 | 우아물때", lead, body, [], [['/area/', '시군구별 물때표'], [nil, "전국 #{label}"]])
      end
    end

    def link_existing(areas)
      by_key = areas.to_h { |a| [[a[:region_slug], a[:city]], a] }
      @site.pages.each do |p|
        if p.data['layout'] == 'spot'
          a = by_key[[p.data['regionSlug'], p.data['city']]]
          next unless a

          p.data['areaLinks'] = [["/area/#{a[:slug]}/", "#{a[:short]} 물때표"]] +
                                a[:acts].map { |k| ["/area/#{a[:slug]}/#{k}/", "#{a[:short]} #{ACTS[k]}"] }
        elsif p.data['layout'] == 'region'
          p.data['areaLinks'] = areas.select { |a| a[:region_slug] == p.data['regionSlug'] }
                                     .map { |a| ["/area/#{a[:slug]}/", "#{a[:short]} 물때표"] }
        end
      end
    end
  end
end
