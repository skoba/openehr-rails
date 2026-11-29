# #46 の残り: context の other_context を黙って落とさない(計画)

Issue: [#46](https://github.com/skoba/openehr-rails/issues/46)(案 3)。裁定: R-20261129-2 の 3。
状態: **案。実装の前にゲート**(`/openehr/v1` で通っていた commit が断られる。挙動の変更)。

測ったもの: openehr-rails master `da2154f`、openehr 2.10.0。anlage は origin/main `1b0536d` を読んだだけ(読み取り)。

## 1. いまの姿

- `GraphBuilder#build!` は `content` だけをたどる。`context_attributes` が読むのは `start_time` と `setting` だけ
  (`graph_builder.rb:42-43` に「other_context はまだ保存しない」とある)
- `/openehr/v1` に `context.other_context`(ITEM_TREE)つきで commit すると 201 が返る。
  REST の `context`、`to_rm.context.other_context` はどちらも nil。AQL のパスは `OpenehrRails::Aql::UnsupportedFeature`
  (2026-11-28 に測った。#46 のコメント)
- 黙って落ちるので、送った側は保存されたと思う
- commit の入口は 2 つ: `/openehr/v1` の create・update(`compositions_controller.rb:35,54`)と、
  scaffold の `Storable`(`graph_persister.rb:23`)。`Storable` は `other_context` を作らない(lib に書く所が無い)
- anlage(`1b0536d`): `other_context` が出るのは OPT の fixture の制約だけ。アプリのコードは書かない。
  このリポジトリの OPT の fixture でも、`other_context` の existence は 0..1(必須ではない)

## 2. 先に決めること: 保存できないあいだ、どうするか

### 案 A(推す): commit を断る(422)

- `RequiredAttributes.check!` と同じ場所で、`context.other_context` があれば
  `OpenehrRails::Rm::UnsupportedAttributes`(新しい例外。`paths` を持つ)を投げる。
  `/v1` は `MissingRequiredAttributes` と同じく 422 で返す。本文は
  `context/other_context is not stored yet; commit without it`(パスを名指し)
- 削除の commit(`deleting:`)では調べない(#121 と同じ)
- 得るもの: 受けた値を落とすことが無くなる。送った側が、保存されないと分かる。#121 の 422 と同じ形で、例外の道が 1 つ増えるだけ
- 失うもの: `other_context` を送る host は、それを外すまで commit できない。いまの呼び手(anlage、scaffold)は送らない
- 保存ができたら(3 節)、この拒否を外す。拒否を外すことも挙動の変更なので、同じ PR で Upgrade note に書く

### 案 B(採らない): 受けて、落としたことを知らせる

- 201 のまま、応答の header か warning のログで「other_context は保存していない」と知らせる
- 採らない理由: 値は落ちたまま。201 は「保存した」という意味で、知らせを読まない呼び手には、いまと同じ。
  header・ログを読むことが、どの呼び手にも約束されていない

## 3. そのあとの段: 保存と読み戻し(この計画では決めない。別のゲート)

候補だけを書く:

- 3.1 `context.other_context` を、node の部分木として持つ(`rm_attribute_name: 'context'` の下)。
  `GraphBuilder` が `content` と同じ道で ITEM_TREE をたどり、`CanonicalSerializer`・`RmObjectBuilder` が戻す。
  AQL は `c/context/other_context[...]` のパスを、node をたどって引ける。migration なし(node の表はある)
- 3.2 JSON のまま `openehr_rm_compositions.extra` に持つ。REST と `to_rm` は戻せるが、AQL で引けない。
  3.1 までのつなぎにしかならない
- 推すのは 3.1。患者の CLUSTER を `other_context` に置く案(#46 の本文、referral v0.2)の前提になる

## 4. 進め方

- ゲートで 2 節が決まったら: Issue #46 に書き足して(または案 3 を新しい Issue に分けて)、
  1 Issue = 1 PR で、Red から。spec: `other_context` つきの commit が 422(パスを名指し)、
  無い commit と削除は今のとおり、`Storable` の記録は今のとおり
- semver の見込み: 案 A は minor(通っていた commit が断られる)。棚卸しで決める
- 変更履歴は `changelog.d/` の断片

## 5. ゲートで決めてほしいこと

1. 保存できないあいだ: 案 A(断る、422)か、案 B(受けて知らせる)か
2. 案 A なら: Issue は #46 のまま進めるか、案 3(保存)を新しい Issue に分けて #46 を閉じるか
3. 3 節の保存(3.1)を、次の計画に進めてよいか
