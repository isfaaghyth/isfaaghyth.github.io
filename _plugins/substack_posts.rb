# Pulls posts from the Substack RSS feed at build time and merges them with
# the local Jekyll posts into `site.data.all_posts` (newest first), so the home
# page, /blog/ and search list both sources together.
#
# Each entry: title, url, date, emoticon, source ("blog" | "substack"),
# external (true for Substack).
#
# Substack answers 403 to GitHub Actions runners (any User-Agent), so when the
# direct fetch fails the feed is read through rss2json.com instead. The last
# good list is kept in .cache/substack/ (persisted in CI with actions/cache),
# so if both fail the previous posts are still listed.
require "fileutils"
require "json"
require "net/http"
require "rexml/document"
require "time"
require "uri"

module SubstackPosts
  CACHE_FILE = ".cache/substack/posts.json"
  PROXY = "https://api.rss2json.com/v1/api.json?rss_url="

  class Generator < Jekyll::Generator
    safe true
    priority :high

    def generate(site)
      local = site.posts.docs.map do |post|
        {
          "title" => post.data["title"].to_s,
          "url" => post.url,
          "date" => post.date,
          "emoticon" => post.data["emoticon"],
          "tags" => Array(post.data["tags"]),
          "source" => "blog",
          "external" => false,
        }
      end

      feed_url = site.config.dig("substack", "feed").to_s
      remote = feed_url.empty? ? [] : substack_posts(site, feed_url)

      site.data["all_posts"] = (local + remote).sort_by { |p| p["date"] }.reverse
    end

    private

    def substack_posts(site, url)
      cache = File.join(site.source, CACHE_FILE)
      items = from_rss(fetch(url)) || from_proxy(fetch(PROXY + URI.encode_www_form_component(url)))

      if items
        FileUtils.mkdir_p(File.dirname(cache))
        File.write(cache, JSON.generate(items))
      elsif File.exist?(cache)
        Jekyll.logger.warn "Substack:", "feed unavailable, using cached posts"
        items = JSON.parse(File.read(cache))
      else
        Jekyll.logger.warn "Substack:", "feed unavailable and no cache, skipping"
        return []
      end

      Jekyll.logger.info "Substack:", "#{items.size} posts"
      items.map do |i|
        {
          "title" => i["title"],
          "url" => i["url"],
          "date" => Time.parse(i["date"]).localtime,
          "emoticon" => nil,
          "tags" => [],
          "source" => "substack",
          "external" => true,
        }
      end
    end

    def fetch(url, redirects = 5)
      uri = URI(url)
      redirects.times do
        res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                              open_timeout: 10, read_timeout: 30) do |http|
          http.get(uri.request_uri, "User-Agent" => "isfa.dev feed reader")
        end
        return res.body if res.is_a?(Net::HTTPSuccess)
        unless res.is_a?(Net::HTTPRedirection)
          Jekyll.logger.warn "Substack:", "#{uri.host} returned #{res.code}"
          return nil
        end

        uri = URI.join(uri.to_s, res["location"])
      end
      nil
    rescue StandardError => e
      Jekyll.logger.warn "Substack:", "#{uri&.host} fetch failed (#{e.class}: #{e.message})"
      nil
    end

    # RSS XML -> [{title, url, date}] or nil.
    def from_rss(xml)
      return nil if xml.to_s.empty?

      doc = REXML::Document.new(xml)
      items = REXML::XPath.match(doc, "//channel/item").map do |item|
        entry(item.elements["title"]&.text, item.elements["link"]&.text, item.elements["pubDate"]&.text)
      end
      items.compact
    rescue StandardError => e
      Jekyll.logger.warn "Substack:", "feed parse failed (#{e.class}: #{e.message})"
      nil
    end

    # rss2json response -> [{title, url, date}] or nil. Its pubDate is UTC
    # without a zone ("2026-12-19 08:10:29").
    def from_proxy(json)
      return nil if json.to_s.empty?

      data = JSON.parse(json)
      return nil unless data["status"] == "ok"

      Array(data["items"]).map do |item|
        date = item["pubDate"].to_s
        entry(item["title"], item["link"], date.empty? ? nil : "#{date} UTC")
      end.compact
    rescue StandardError => e
      Jekyll.logger.warn "Substack:", "proxy parse failed (#{e.class}: #{e.message})"
      nil
    end

    def entry(title, link, date)
      title = title.to_s.strip
      link = link.to_s.strip
      return nil if title.empty? || link.empty? || date.nil?

      { "title" => title, "url" => link, "date" => Time.parse(date).utc.iso8601 }
    end
  end
end
