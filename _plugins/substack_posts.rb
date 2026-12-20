# Pulls posts from the Substack RSS feed at build time and merges them with
# the local Jekyll posts into `site.data.all_posts` (newest first), so the home
# page, /blog/ and search list both sources together.
#
# Each entry: title, url, date, emoticon, source ("blog" | "substack"),
# external (true for Substack). The last good feed is kept in .cache/ so a
# failed fetch (offline, Substack down) still lists the previous posts.
require "fileutils"
require "net/http"
require "rexml/document"
require "time"
require "uri"

module SubstackPosts
  CACHE_FILE = ".cache/substack/feed.xml"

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
      remote = feed_url.empty? ? [] : parse(load_feed(site, feed_url))

      site.data["all_posts"] = (local + remote).sort_by { |p| p["date"] }.reverse
    end

    private

    def load_feed(site, url)
      cache = File.join(site.source, CACHE_FILE)
      body = fetch(URI(url))
      if body
        FileUtils.mkdir_p(File.dirname(cache))
        File.write(cache, body)
        return body
      end
      Jekyll.logger.warn "Substack:", "using cached feed" if File.exist?(cache)
      File.exist?(cache) ? File.read(cache) : nil
    end

    def fetch(uri, redirects = 5)
      redirects.times do
        res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                              open_timeout: 10, read_timeout: 30) do |http|
          http.get(uri.request_uri, "User-Agent" => "isfa.dev feed reader")
        end
        return res.body if res.is_a?(Net::HTTPSuccess)
        unless res.is_a?(Net::HTTPRedirection)
          Jekyll.logger.warn "Substack:", "feed returned #{res.code}"
          return nil
        end

        uri = URI.join(uri.to_s, res["location"])
      end
      nil
    rescue StandardError => e
      Jekyll.logger.warn "Substack:", "feed fetch failed (#{e.class}: #{e.message})"
      nil
    end

    def parse(xml)
      return [] if xml.to_s.empty?

      doc = REXML::Document.new(xml)
      REXML::XPath.match(doc, "//channel/item").filter_map do |item|
        title = item.elements["title"]&.text.to_s.strip
        link = item.elements["link"]&.text.to_s.strip
        date = item.elements["pubDate"]&.text
        next if title.empty? || link.empty? || date.nil?

        {
          "title" => title,
          "url" => link,
          "date" => Time.parse(date).localtime,
          "emoticon" => nil,
          "tags" => [],
          "source" => "substack",
          "external" => true,
        }
      end
    rescue StandardError => e
      Jekyll.logger.warn "Substack:", "feed parse failed (#{e.class}: #{e.message})"
      []
    end
  end
end
