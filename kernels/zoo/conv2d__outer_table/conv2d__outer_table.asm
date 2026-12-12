{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set q = cr.input_formats ~ '.L' %}
{% set oq = cr.output_formats ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set short_sweep = stride == 1 and act_out0 == 'hardswish' %}
{% set samples = 8 if dw and (in0_d3 > 7 or short_sweep) else 16 %}
{# Channel lanes already match the handed layout and are full except the tail.
   For a same-size depthwise stencil, each horizontal tap can cross at most
   one edge. Use the guard word to preload the first weight digit. #}
{% set short_dw = dw and stride == 1 and in0_d3 <= 7 and in0_d3 == out0_d3 %}
{% set clip_small = short_dw and kh == 5 and kw == 5 and padding == 2 and in0_d3 >= 5 and in0_d2 >= 5 and out0_d2 == in0_d2 and ib <= 5 %}
{% if clip_small and short_sweep %}{% set samples = 4 %}{% endif %}

{% macro dot_lane(prefetch, advance=false, branch='') %}
    {% for digit in range(3) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1
        {% if not loop.last or prefetch %}; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0{% endif %}
        {% if loop.first and advance %}; INC LR13 1{% endif %}
        {% if loop.last and branch %}; BLT.S LR13 LR14 {{branch}}{% endif %} ;;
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
    SET LR4 CR0 ; SET LR15 CR0 ;;
    SUB LR4 LR4 {{cr.origin}} ; DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1{% if loop.last and dw %} ; BGE.S {{q}} {{cr.input_formats}}.H select_wide{% endif %} ;;{% endfor %}
{% macro stencil(s, digits, pitch=digits) %}
{# Pipeline every depthwise digit width when the center column is in bounds.
   Keep the guarded fallback for geometries with a padded center column. #}
{% set clip = clip_small and not s %}
{% set pipelined = not clip and dw and (out0_d3 - 1) * stride < in0_d3 %}
{% set short = short_dw and not s and not pipelined %}
{% set sq = cr.output_formats ~ '.H' if s else q %}
{% if clip %}
    # Clip once per output position, then stream only valid channel vectors.
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR13 30 ; DEC LR4 {{2 * ib}} ;;
row{{s}}:
    SET LR3 CR0 ; SET LR15 LR2 ;;
    INC LR15 2 ;;
    BLT.S LR15 {{cr.idims}}.L pixel{{s}} ;;
    SET LR15 {{cr.idims}}.L ;;
    DEC LR15 1 ;;
pixel{{s}}:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 4 ;;
block{{s}}:
    SET LR7 LR6 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ADD LR8 LR4 LR5 ; SET LR9 LR12 ;;
    ADD LR7 LR6 LR13 ; SET LR10 CR0 ; BEQ LR3 CR0 clip_x0 ;;
    INC LR10 1 ;;
    BEQ LR3 LR10 clip_x1 ;;
    SET LR10 {{cr.idims}}.H ;;
    DEC LR10 2 ;;
    BLT.S LR3 LR10 clip_x2 ;;
    BEQ LR3 LR10 clip_x3 ;;
    {% for left, right in [(0,2),(0,1),(0,0),(1,0),(2,0)] %}
    {% set n = 5 - left - right %}
clip_x{{4 - loop.index0}}:
    INC LR7 {{3 + 3 * left}} ; LD.MULT R0 LR7 {{cr.weights}}{% if left %} ; INC LR8 {{left * ib}}{% endif %} ;;
clip_ky{{4 - loop.index0}}:
    {% set tag = 4 - loop.index0 %}
     {% for x in range(n) %}
     {% set residual = x + left in [1,2,3] %}
     LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
     {% if residual %}
     MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}} ;;
     {% endif %}
     MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR7 {{cr.weights}}
       {% if loop.last %}; INC LR7 {{3 + 3 * (5 - n) - residual|int}} ; INC LR8 {{(in0_d3 - n + 1) * ib}} ; INC LR9 1 ; BLT.S LR9 LR15 clip_ky{{tag}}
       {% else %}; INC LR7 {{3 - residual|int}} ; INC LR8 {{ib}}{% endif %} ;;
    {% endfor %}
    {% if not loop.last %}B finish_clip ;;
    {% endif %}
    {% endfor %}
finish_clip:
{% else %}
row{{s}}:
    SET LR3 CR0 ;;
pixel{{s}}:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    {% if s %}SET LR6 {{cr.tap_config}}.H ; SET LR15 LR2 ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% else %}INC LR6 4 ;;{% endif %}
block{{s}}:
    SET LR7 LR6 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for digit in range(digits) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
        {% if loop.last and pipelined %}; DEC LR7 {{digits - 1}}{% else %}; INC LR7 {{pitch - digits + 1 if loop.last else 1}}{% endif %}{% if not loop.last %} ; LD.MULT R0 LR7 {{cr.weights}}{% elif dw %} ; ADD LR8 LR4 LR5 ; SET LR9 LR2{% endif %} ;;
    {% endfor %}
    {% if not dw %}SET LR8 LR4 ; SET LR9 LR2 ;;{% endif %}
    {% if padding %}DEC LR9 {{padding}}{% if pipelined %} ; DEC LR8 {{ib}}{% endif %} ;;
    {% elif pipelined %}DEC LR8 {{ib}} ;;{% endif %}
    {% if short or (pipelined and not s) %}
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
    {{tap(x, x != padding)}}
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
    {% if s %}INC LR7 {{pitch}}{% else %}ADD LR7 LR7 {{cr.tap_config}}.L{% endif %} ; INC LR8 {{ib}} ; INC LR10 1 ;;
    {% endif %}
    {% endfor %}
    {% if not pipelined %}
    B next_ky{{s}} ;;
skip_ky{{s}}:
    {% if short or s %}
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
{% endif %}

    # Average sub-bin samples of the activation table, not the preactivations.
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    {% if pipelined %}INC LR7 {{pitch}} ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ; INC LR14 {{samples - 2}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ;;
sample{{s}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample{{s}} ;;
     INC LR11 1 ; SET LR10 CR0{% if clip %} ; LD.MULT R0 LR11 {{cr.weights}}{% if ob > 1 %} ; INC LR5 1{% endif %}{% endif %} ;;
     {% if not clip %}LD.MULT R0 LR11 {{cr.weights}} ;;{% endif %}
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum{{s}}:
     MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum{{s}} ;;
     {% if clip %}
     {% if ob > 1 %}
     BGE.S LR5 {{cr.blocks_formats}}.L tail{{s}} ;;
     MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
     INC LR1 1 ; INC LR6 {{3 * (1 + kh * kw)}} ; B block{{s}} ;;
tail{{s}}:
     {% endif %}
     MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;
     {% else %}
     MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD{% if ob > 1 %} ; INC LR5 1{% endif %} ;;
    {% if ob > 1 %}
    BGE.S LR5 {{cr.blocks_formats}}.L tail{{s}} ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
     INC LR1 1 ; SET LR6 LR7 ; B block{{s}} ;;
tail{{s}}:
    {% endif %}
     ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;
     {% endif %}
    INC LR1 1 ; INC LR3 {{stride}} ; INC LR4 {{stride * ib}} ;;
    BLT.S LR3 {{cr.odims}}.H pixel{{s}} ;;
    {% if clip %}
    INC LR2 1 ; SET LR10 CR0 ;;
    BGE.S LR2 {{cr.odims}}.L clip_done ;;
    INC LR10 3 ;;
    BGE.S LR2 LR10 clip_advance ;;
    DEC LR13 15 ; DEC LR4 {{in0_d3 * ib}} ; B row{{s}} ;;
clip_advance:
    INC LR12 1 ; B row{{s}} ;;
    {% else %}
    INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 {{cr.odims}}.L row{{s}} ;;
    {% endif %}
clip_done{{'' if clip else s}}:
    HALT ;;
    {% if pipelined %}
skip_ky{{s}}:
    INC LR7 {{pitch * kw}} ; INC LR8 {{ib * kw}} ; B next_ky{{s}} ;;
    {% endif %}
{% endmacro %}
{# Narrow depthwise rows use the leading two digits on small 5x5 planes.
   Keep the three-row pitch so the wider-format paths retain their offsets. #}
{% set compact = short_dw and kh == 5 and kw == 5 and padding == 2 %}
{{stencil('', 2 if compact else 3, 3)}}
{% if dw %}
select_wide:
    BGE.S {{q}} {{cr.blocks_formats}}.H row_wide ;;
{{stencil('_medium', 4, 7)}}
{{stencil('_wide', 7)}}
{% endif %}
