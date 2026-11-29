# #141: context の other_context を保存して読み戻す(計画)

Issue: [#141](https://github.com/skoba/openehr-rails/issues/141)(#46 の案 3 から分けた。enhancement)。
裁定: R-20261129-3 の 1 の 3(計画書とゲート報告まで。実装はゲートのあと)。
状態: **案。実装の前にゲート**。

測ったもの: openehr-rails master `eff2565`(#136・#138 のあと)、#142 の branch(`UnsupportedAttributes`)、
openehr 2.10.0(worktree で解決された版)。openehr-ruby は origin/master `6e0277d` を読んだだけ(読み取り)。

## 1. いまの姿

- #142 のあと: `context.other_context` つきの commit は、`UnsupportedAttributes` で 422(`/context/other_context` を名指し)
- `GraphBuilder#build!` がたどるのは `content` だけ。`CanonicalSerializer#serialize_context` と
  `RmObjectBuilder#build_event_context` は、`start_time` と `setting` だけを書く
- openehr 2.10.0 の `EventContext` は `other_context` を持てる(`attr_accessor`、`new(other_context:)`)
- **AQL は、gem の側で通らない**(2026-11-29 に測った。RM の `EventContext#other_context` に ITEM_TREE を
  手で入れて、`OpenEHR::AQL` に渡した):
  - `SELECT c/context/other_context[at0001]/items[at0002]/value/value …` →
    `OpenEHR::AQL::ExecutionError: path predicates on a non-Pathable value are not supported (other_context)`
  - 同じパスを `WHERE` に書いても、同じ例外
  - `CONTAINS ELEMENT el[at0002]` は、`other_context` の中の ELEMENT を見つけない(`[]`)
  - 理由(コードを読んだ): `PathEvaluator` は、`EventContext` では `end_time`・`setting`・`start_time` だけを
    たどる(`TYPED_TERMINAL_HOPS`)。`other_context` は path attribute でも terminal hop でもない。
    openehr-ruby origin/master `6e0277d`(2.11.0 のリリースの PR のあと)でも同じ

## 2. 保存の形: node の部分木(migration なし)

- `GraphBuilder#build!` が、`content` のあとに `context.other_context` を 1 本の部分木として作る。
  根の node は `parent_id: nil`、`rm_attribute_name: 'other_context'`、`path: '/context/other_context[at0001]'`
  (`child_path` と同じ書き方)。下の CLUSTER・ELEMENT・data value は、`content` と同じ `build_node` の道
- migration は要らない。`openehr_rm_nodes` は `parent_id` が null を許し、`rm_attribute_name` は文字列。
  `Composition#content_nodes` は `rm_attribute_name: 'content'` で絞るので、いまの読み手(REST の content、
  `to_rm` の content、FHIR)に、この node は混ざらない
- `Composition` に `has_one :other_context_node`(`parent_id: nil, rm_attribute_name: 'other_context'`)を足す
- 型: `_type` を書いて送るのが canonical JSON のふつう。`_type` の無い根は ITEM_TREE とみなす
  (`infer_type` に `'other_context'` の行を足す)。ITEM_SINGLE・ITEM_TABLE は、いまの content と同じく
  保存はできるが `to_rm` で `UnsupportedRmTypeError`(#44・#45 の範囲。ここでは広げない)
- 採らない案: JSON のまま `openehr_rm_compositions.extra` に持つ(#46 の計画 3.2)。REST・`to_rm` は戻せるが、
  `DataValue.at_path`(`find_by_path` の RM 側)にも、あとで AQL にも届かない

## 3. 読み戻し

- REST(canonical JSON): `serialize_context` が `'other_context' => serialize_node(other_context_node)` を足す。
  キーの順は `_type`・`start_time`・`setting`・`other_context`
- `to_rm`: `build_event_context` が `other_context: build_node(other_context_node)` を渡す
- `find_by_path`: data value の `path` は `/context/other_context[at0001]/items[at0002]/value` になり、
  `DataValue.at_path` で引ける(いまの content と同じ仕組み)
- AQL: **openehr の gem が `EventContext#other_context` をたどれるようになるまで、引けない**。
  このリポジトリの `DatasetAdapter` は `to_rm` を渡すだけなので、gem が対応すれば、こちらは
  下限を上げるだけで済む見込み。依存の方針のとおり、上流で直す(Issue の投稿は人間。文面の案は 7 節)
- FHIR: 変えない(context から読むのは start_time だけ)

## 4. 段取り

推すのは、2 段に分けること。

- **段 1(このリポジトリだけ)**: 保存、REST・`to_rm`・`find_by_path` の読み戻し。同じ PR で、
  `UnsupportedAttributes.check!` から `other_context` を外す(断っていた commit が、また通る)。
  AQL の `c/context/other_context…` は、いまと同じく `UnsupportedFeature`(gem の例外を Executor が包む)。
  黙って落ちるのではなく、例外になる
- **段 2(上流のリリースのあと)**: openehr が `other_context` をたどれる版を出したら、gemspec の下限を
  上げて、AQL の spec(`SELECT`・`WHERE`)を足す。依存の変更なので、人間のマージ
- 採らない案: 段 2 まで、拒否を続ける。REST と `to_rm` で戻せる値を、AQL のために断り続けることになる
- `UnsupportedAttributes` の扱い(段 1): クラスと `rescue_from` は残し、`check!` は何も断らない形にする案を推す。
  公開の定数を消すと、`rescue` しているホストが壊れる。消すなら、別の Issue で、メジャーの判断と一緒に

## 5. spec(Red から)

段 1:

- `other_context`(ITEM_TREE、ELEMENT 1 つ、CLUSTER の下の ELEMENT 1 つ)つきの commit が通り、REST の
  canonical JSON に、送ったとおりに戻る(red: いまは 422)
- `to_rm.context.other_context` が `ItemTree` で、ELEMENT の値が戻る(red)
- `find_by_path('/context/other_context[at0001]/items[at0002]/value', …)` は、FIELD_MAP に無いパスなので
  RM 側を引く。当たるか(red)
- `content_nodes` に `other_context` の node が混ざらない(regression pin)
- `other_context` の無い commit、削除、`Storable` の記録は、いまのとおり(regression pin)
- AQL の `c/context/other_context[at0001]/…` は `UnsupportedFeature`(段 1 の pin。段 2 で入れ替える)

段 2: `SELECT` と `WHERE` で、送った値が返る・当たる。

## 6. semver の見込み

- 段 1: minor(断っていた commit が通る。REST の応答に `other_context` が出る。公開のシグネチャは変えない)
- 段 2: 依存の下限の引き上げと、AQL で引けるパスが増える。minor の見込み。どちらも棚卸しで決める
- Upgrade note(段 1): #142 で 422 になった commit が、また 201 になり、`other_context` が保存される

## 7. 上流(openehr-ruby)の Issue の文面の案(投稿は人間)

> **AQL: navigate EVENT_CONTEXT.other_context**
>
> `PathEvaluator` reaches `start_time`, `setting` and `end_time` on an `EventContext`
> (`TYPED_TERMINAL_HOPS`), but not `other_context`. With an `ItemTree` (archetype node id `at0001`, one `Element`
> `at0002` holding a `DvText`) set as a composition's `context.other_context`, on openehr 2.10.0:
>
> ```
> SELECT c/context/other_context[at0001]/items[at0002]/value/value FROM EHR e CONTAINS COMPOSITION c
> # => OpenEHR::AQL::ExecutionError: path predicates on a non-Pathable value are not supported (other_context)
> ```
>
> The same path in `WHERE` raises the same error, and `CONTAINS ELEMENT el[at0002]` does not find the
> element inside `other_context` (`[]`).
>
> Expected: `other_context` is navigated like a content structure (its node predicates matched), so the
> `SELECT` returns `[['…']]` and the `WHERE` matches. Whether `CONTAINS` should descend into
> `context/other_context` is a question for the spec; at least the path form above.

## 8. ゲートで決めてほしいこと

1. 保存の形: node の部分木(2 節、migration なし)でよいか
2. 段取り: 段 1 で拒否を外し、AQL は段 2(上流のリリースのあと)でよいか。それとも、AQL まで通るまで拒否を続けるか
3. `UnsupportedAttributes`: 段 1 で、クラスと `rescue_from` を残し、何も断らない形にしてよいか
4. 7 節の文面で、上流に Issue を立ててもらえるか(人間が投稿)
