{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set q = cr.input_formats ~ '.L' %}
{% set oq = cr.output_formats ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set pq = cr.output_formats ~ '.H' %}
{% set samples = 8 if dw and in0_d3 > 7 else 16 %}
{% set aligned = dw and cout % 128 == 0 and stride == 2 and kh == 3 and kw == 3 and padding == 1 and in0_d2 == 2*out0_d2 and in0_d3 == 2*out0_d3 and out0_d3 % 2 == 0 %}
{# Channel lanes already match the handed layout and are full except the tail.
   For a same-size depthwise stencil, each horizontal tap can cross at most
   one edge. Use the guard word to preload the first weight digit. #}
{% set short_dw = dw and stride == 1 and in0_d3 <= 7 and in0_d3 == out0_d3 %}

{% macro dot_lane(prefetch, advance=false, branch='') %}
    {% for digit in range(3) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1
        {% if not loop.last or prefetch %}; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0{% endif %}
        {% if loop.first and advance %}; INC LR13 1{% endif %}
        {% if loop.last and branch %}; BLT.S LR13 LR14 {{branch}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{# Move contiguous runs across the pixel boundary without shifting the
   cyclic window to an unsupported alignment. #}
{% macro lists(a, b, m) %}
    SET LR8 {{cr.lane_seed}} ; SET LR9 {{cr.lane_seed}} ;;
    ADDBI LRD8 4 ;;
    SET LR8 {{cr.lane_seed}} ;;
    {% if m %}ADDBI LRD8 {{-m}} ;;{% endif %}
    SET LR10 LR8 ; SET LR11 LR9 ;;
    {% if a or b %}{% if a %}ADDBI LRD8 {{a}}{% endif %}{% if a and b %} ; {% endif %}{% if b %}ADDBI LRD10 {{b}}{% endif %} ;;{% endif %}
{% endmacro %}
{% macro move8(m=0, step=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{pq}} ; ACC.RESHAPE LRD8 LRD10 {{m}}{% if step %} ; ADDBI LRD8 8 ; ADDBI LRD10 8{% endif %} ;;
{% endmacro %}
{% macro pack(tag) %}
    SET LR15 CR0 ;; INC LR15 {{16 + ob}} ;;
    {% for row in range((2 * cout + 127) // 128) %}
    {% set tail_ds = cr.ds_pair ~ '.H' if loop.last else ds %}
    {% set startrow = row * 128 %}
    {% if out0_d3 % 2 and startrow >= cout %}
    BNE LR1 LR15 real_{{tag}}_{{row}} ;;
    ACTIVATE.QUANTIZE identity {{cr.input_formats}}.H {{oq}} {{cr.out0}} LR6 ; B end_{{tag}}_{{row}} ;;
real_{{tag}}_{{row}}:
    {% endif %}
    {% set direct = startrow + 128 <= cout or (cout % 128 == 0 and startrow >= cout) %}
    {% if direct and startrow < cout %}
    SET LR12 CR0 ;; INC LR12 {{16 + row}} ; LD.MULT R0 LR12 {{cr.samples}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{pq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR6 ;;
    {% else %}
    SET LR12 CR0 ;;
    INC LR12 3 ; LD.MULT R0 LR12 {{cr.weights}} ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
    {% for src in range(2 * ob) %}
    {% set start = (src // ob) * cout + (src % ob) * 128 %}
    {% set end = [(src // ob + 1) * cout, start + 128] | min %}
    {% set lo = [start, row * 128] | max %}
    {% set hi = [end, (row + 1) * 128] | min %}
    {% if hi > lo %}
    {% set count = hi - lo %}
    {% set tail = count % 8 %}
    {% set a = lo - start %}
    {% set b = lo - row * 128 %}
    {% if src >= ob and out0_d3 % 2 %}BEQ LR1 LR15 packed_{{tag}}_{{row}} ;;{% endif %}
    SET LR12 CR0 ;; INC LR12 {{16 + src}} ; LD.MULT R0 LR12 {{cr.samples}} ;;
    {% if count == 128 and not a and not b %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{pq}} ; ACC.ADD.FIRST ;;
    {% else %}
    {% if count // 8 %}
    {{lists(a, b, 0)}}
    {% if count // 8 > 4 %}
    SET LR13 CR0 ;; INC LR13 {{count // 8 - 1}} ;;
move_{{tag}}_{{row}}_{{src}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{pq}} ; ACC.RESHAPE LRD8 LRD10 0 ; DEC LR13 1 ;;
    ADDBI LRD8 8 ; ADDBI LRD10 8 ; BGE.S LR13 CR0 move_{{tag}}_{{row}}_{{src}} ;;
    {% else %}
    {% for i in range(count // 8) %}{{move8(0, not loop.first)}}{% endfor %}
    {% endif %}
    {% endif %}
    {% if tail %}
    {{lists(a + count - tail, b + count - tail, 8 - tail)}}
    {{move8(8 - tail)}}
    {% endif %}
    {% endif %}
    {% endif %}
    {% endfor %}
packed_{{tag}}_{{row}}:
    ACTIVATE.QUANTIZE identity {{tail_ds}} {{oq}} {{cr.out0}} LR6 ;;
    {% endif %}
    {% if out0_d3 % 2 and startrow >= cout %}end_{{tag}}_{{row}}:{% endif %}
    INC LR6 1 ;;
    {% endfor %}
{% endmacro %}

{% macro dense(n, tag) %}
    SET LR13 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR12 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR11 {{cr.weights}} LR0{% if n > 2 %} ; INC LR14 {{n-2}}{% endif %} ;;
    {% if n <= 4 %}
    {% for c in range(n) %}
    {% if c %}INC LR13 1 ;;{% endif %}
    {{dot_lane(not loop.last)}}
    {% endfor %}
    {% else %}
    DEC LR13 1 ;;
dot_{{tag}}:
    {{dot_lane(true, true, 'dot_' ~ tag)}}
    {{dot_lane(false, true)}}
    {% endif %}
{% endmacro %}

{% macro tap(tag, preloaded=false, digits=3, init_cursor=false) %}
    {% if dw %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0{% if not preloaded or init_cursor %} ; SET LR11 LR7{% endif %} ;;
    {% if not preloaded %}LD.MULT R0 LR11 {{cr.weights}} ;;{% endif %}
    {% for digit in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last %}; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% else %}
    SET LR12 LR8 ; SET LR11 LR7 ;;
    {% if cin >= 128 %}
    SET LR15 LR8 ;;
    {% if cin >= 256 %}INC LR15 {{cin // 128 - 1}} ;;{% endif %}
chunk_{{tag}}:
    {{dense(128, tag ~ '_full')}}
    INC LR12 1 ; BLT.S LR12 LR15 chunk_{{tag}} ;;
    {% endif %}
    {% if cin % 128 %}{{dense(cin % 128, tag ~ '_tail')}}{% endif %}
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR15 CR0 ; SET LR6 CR0 ;;
    SUB LR4 LR4 {{cr.origin}}.L ; DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
{% macro sweep(s, pipelined=false, pitch=2) %}
    # Average sub-bin samples of the activation table, not the preactivations.
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    INC LR14 {{samples - 2}}{% if pipelined %} ; INC LR7 {{pitch}}{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{pq}} {{cr.samples}} LR10 ;;
sample{{s}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{pq}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample{{s}} ;;
    INC LR11 1 ; SET LR10 CR0 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{pq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum{{s}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{pq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum{{s}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{pq}} ; ACC.ADD ;;
{% endmacro %}

{% macro aligned_stencil() %}
    # Traverse a whole channel block before advancing to the next one.
    # Each 128-channel pixel occupies a complete row even in the pair layout.
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    INC LR7 4 ; INC LR12 {{ob}} ;;
aligned_block:
    SET LR6 LR5 ; SET LR2 CR0 ; ADD LR4 LR5 LR0 ;;
    SUB LR4 LR4 {{cr.origin}}.L ;;
aligned_row:
    SET LR3 CR0 ;;
aligned_pixel:
    SET LR11 LR7 ; SET LR8 LR4 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ;;
    {% for y in range(3) %}
    {% if y == 0 %}BEQ LR2 CR0 aligned_skip_top ;;{% endif %}
    LD.MULT R0 LR11 {{cr.weights}} ; BNE LR3 CR0 aligned_left_{{y}} ;;
    INC LR8 {{ib}} ; INC LR11 2 ; LD.MULT R0 LR11 {{cr.weights}} ; B aligned_center_{{y}} ;;
aligned_left_{{y}}:
    {% for x in range(3) %}
    {% if x == 1 %}aligned_center_{{y}}:{% endif %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; INC LR8 {{ib}}{% if not loop.last %} ; LD.MULT R0 LR11 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if y == 0 %}
    B aligned_next_top ;;
aligned_skip_top:
    INC LR11 6 ; INC LR8 {{3*ib}} ;;
aligned_next_top:
    {% endif %}
    {% if y != 2 %}ADD LR8 LR8 {{cr.rowsteps}}.L ;;{% endif %}
    {% endfor %}
    {{sweep('_aligned')}}
    ACTIVATE.QUANTIZE identity {{ds}} {{pq}} {{cr.samples}} LR10 ;;
    LD.MULT R0 LR10 {{cr.samples}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{pq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR6 ;;
    INC LR6 {{ob}} ; INC LR3 2 ; INC LR4 {{2*ib}} ;;
    BLT.S LR3 {{cr.odims}}.H aligned_pixel ;;
    INC LR2 2 ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 {{cr.odims}}.L aligned_row ;;
    INC LR7 20 ; INC LR5 1 ;;
    BLT.S LR5 LR12 aligned_block ;;
    HALT ;;
{% endmacro %}
    {% if dw %}
    SET LR14 CR0 ;; INC LR14 255 ;; INC LR14 57 ;;
    BGE.S {{q}} LR14 select_wide ;;
    {% endif %}
{% macro stencil(s, digits, pitch=digits) %}
{% set short = short_dw and not s %}
{% set pipelined = dw and not short and s != '_wide' and (out0_d3 - 1) * stride < in0_d3 %}
{% set interior = pipelined and in0_d3 >= kw and kw > padding + 1 %}
{% set sq = pq %}
row{{s}}:
    SET LR3 CR0 ;;
pair{{s}}:
    SET LR1 CR0 ;; INC LR1 16 ;;
pixel{{s}}:
    {% if interior %}
    SET LR12 {{cr.idims}}.H ; SET LR13 CR0 ;;
    DEC LR12 {{kw - 1 - padding}}{% if padding %} ; INC LR13 {{padding}}{% endif %} ;;
    {% endif %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
    {% if s %}SET LR7 {{cr.origin if s == '_wide' else cr.tap_config}}.H ;;
    {% else %}INC LR7 4 ;;{% endif %}
    {% if s or pipelined %}SET LR15 LR2 ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% endif %}
block{{s}}:
    LD.MULT R0 LR7 {{cr.weights}} ;;
    {% for digit in range(digits) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
        {% if loop.last and pipelined %}; DEC LR7 {{digits - 1}}{% else %}; INC LR7 {{pitch - digits + 1 if loop.last else 1}}{% endif %}{% if not loop.last %} ; LD.MULT R0 LR7 {{cr.weights}}{% elif dw %} ; ADD LR8 LR4 LR5 ; SET LR9 LR2{% endif %} ;;
    {% endfor %}
    {% if not dw %}SET LR8 LR4 ; SET LR9 LR2 ;;{% endif %}
    {% if padding %}DEC LR9 {{padding}}{% if pipelined %} ; DEC LR8 {{ib}}{% endif %} ;;
    {% elif pipelined %}DEC LR8 {{ib}} ;;{% endif %}
    {% if interior %}
    {% if padding %}BLT.S LR3 LR13 ky{{s}} ;;{% endif %}
    BLT.S LR3 LR12 ky_interior{{s}} ;;
    {% endif %}
    {% if short %}
    SET LR15 LR2 ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% endif %}
ky{{s}}:
    SET LR10 LR3 ;;
    {% if padding %}DEC LR10 {{padding}} ; BLT.S LR9 CR0 skip_ky{{s}} ;;{% endif %}
    BGE.S LR9 {{cr.idims}}.L skip_ky{{s}} ;;
    {% for x in range(kw) %}
    {% if short %}
    {% if x != padding %}
    LD.MULT R0 LR7 {{cr.weights}} ; SET LR11 LR7 ; {{'BLT.S' if x < padding else 'BGE.S'}} LR10 {{'CR0' if x < padding else cr.idims ~ '.H'}} skip_{{x}} ;;
    {% endif %}
    {{tap(x, x != padding, digits)}}
    {% elif pipelined %}
    {# Loads see the advanced weight cursor; the guard sees the old column.
       All three cursors advance even when the horizontal guard is taken. #}
    INC LR7 {{pitch}} ; INC LR8 {{ib}} ; INC LR10 1 ; LD.MULT R0 LR7 {{cr.weights}}
        {% if x < padding %}; BLT.S LR10 CR0 skip_{{x}}{{s}}
         {% elif x > padding %}; BGE.S LR10 {{cr.idims}}.H {{'next_ky' ~ s if loop.last else 'skip_' ~ x ~ s}}{% endif %} ;;
    {{tap(x, true, digits, true)}}
    {% else %}
    {% if x < padding %}BLT.S LR10 CR0 skip_{{x}}{{s}} ;;{% endif %}
    BGE.S LR10 {{cr.idims}}.H skip_{{x}}{{s}} ;;
    {{tap(x, false, digits)}}
    {% endif %}
    {% if not pipelined or not loop.last %}
skip_{{x}}{{s}}:
    {% endif %}
    {% if not pipelined %}
    {% if s or dw %}INC LR7 {{pitch}}{% else %}ADD LR7 LR7 {{cr.tap_config}}.L{% endif %} ; INC LR8 {{ib}} ; INC LR10 1 ;;
    {% endif %}
    {% endfor %}
    {% if not pipelined %}
    B next_ky{{s}} ;;
skip_ky{{s}}:
    {% if dw %}
    INC LR7 {{pitch * kw}} ; INC LR8 {{ib * kw}} ;;
    {% else %}
    {% for x in range(kw) %}ADD LR7 LR7 {{cr.tap_config}}.L{% if not loop.first %} ; INC LR8 {{ib}}{% endif %} ;;{% endfor %}
    INC LR8 {{ib}} ;;
    {% endif %}
    {% endif %}
next_ky{{s}}:
    {% if short or s or pipelined %}
    INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% else %}
    SET LR15 LR2 ; INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% endif %}
    {% if kh > 1 %}BLE.S LR9 LR15 ky{{s}} ;;{% endif %}

    {% if interior %}finish_interior{{s}}:{% endif %}
    {{sweep(s, pipelined, pitch)}}
    {% if ob > 1 %}
    SET LR14 CR0 ;; {% if ob > 2 %}INC LR14 {{ob - 2}} ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{ds}} {{pq}} {{cr.samples}} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; BLE.S LR5 LR14 block{{s}} ;;
    B pixel_end{{s}} ;;
tail{{s}}:
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ds}} {{pq}} {{cr.samples}} LR1 ;;
    INC LR1 1 ;;
pixel_end{{s}}:
    INC LR3 {{stride}} ; INC LR4 {{stride * ib}} ;;
    BGE.S LR3 {{cr.odims}}.H pack{{s}} ;;
    SET LR15 CR0 ;; INC LR15 {{16 + ob}} ;;
    BEQ LR1 LR15 pixel{{s}} ;;
pack{{s}}:
    {{pack(s)}}
    BLT.S LR3 {{cr.odims}}.H pair{{s}} ;;
    INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 {{cr.odims}}.L row{{s}} ;;
    HALT ;;
    {% if pipelined %}
skip_ky{{s}}:
    INC LR7 {{pitch * kw}} ; INC LR8 {{ib * kw}} ; B next_ky{{s}} ;;
    {% endif %}
    {% if interior %}
    # The entire horizontal window is in bounds. Each residual MAC preloads
    # the first weight digit of the next tap; only the input load stands alone.
ky_interior{{s}}:
    {% if padding %}BLT.S LR9 CR0 skip_interior{{s}} ; INC LR7 {{pitch}} ;;{% endif %}
    BGE.S LR9 {{cr.idims}}.L skip_interior{{s}}{% if not padding %} ; INC LR7 {{pitch}}{% endif %} ; LD.MULT R0 LR7 {{cr.weights}} ;;
    {% for x in range(kw) %}
    {% set last_x = loop.last %}
    INC LR8 {{ib}} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    {% for digit in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last or not last_x %}; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}}
        {% else %}; DEC LR7 {{digits - 1}} ; INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% if kh > 1 %}BLE.S LR9 LR15 ky_interior{{s}} ;;{% endif %}
    B finish_interior{{s}} ;;
skip_interior{{s}}:
    # The guard has already advanced the weight cursor by one tap.
    INC LR7 {{pitch * (kw - 1)}} ; INC LR8 {{ib * kw}} ; INC LR9 1 ;;
    ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% if kh > 1 %}BLE.S LR9 LR15 ky_interior{{s}} ;;{% endif %}
    B finish_interior{{s}} ;;
    {% endif %}
{% endmacro %}
{% if aligned %}{{aligned_stencil()}}{% else %}{{stencil('', 2 if dw else 3)}}{% endif %}
{% if dw %}
select_wide:
    BGE.S {{q}} {{cr.tap_config}}.L row_wide ;;
{{stencil('_medium', 2)}}
{{stencil('_wide', 7)}}
{% endif %}
