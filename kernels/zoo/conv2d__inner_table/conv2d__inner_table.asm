{% set pitch = (in0_d3 + 127) // 128 %}
{% set ow = out0_d3 %}
{% set pack = [1, 128 // ow] | max if ow >= 64 or stride == 2 else 1 %}
{% set compact = stride == 1 and ow < 64 and pitch == 1 and kw - padding <= 4 %}
{% set vector = stride == 1 and ow <= 128 and ow % 64 == 0 and kw - padding <= 4 %}
{% set tile = stride == 2 and padding == 0 and pitch in [2, 3] and 64 < ow <= 128 and kw <= 3 and 2 * ow <= in0_d3 %}
{% set wide = tile or (stride == 2 and 64 < ow <= 128 and pitch == 2 and kw <= 4 and kw - padding <= 4) %}
{% set spatial = wide and kw <= 3 and 2 * ow <= in0_d3 %}
{% set pipe = spatial and kh == 3 and kw == 3 and cin // groups == 3 and (tile or (padding == 1 and (out0_d2 - 1) * stride + 1 < in0_d2)) %}
{# Short horizontal dots use two coefficient rows on the wide stride-two
   path; bias and the other paths retain all three residual digits. #}
{% set digits = 2 if wide else 3 %}
{% set narrow = stride == 2 and ow <= 16 and pitch == 1 and padding <= 2 and cin == groups == cout %}
{% set tap_rows = 3 * kw * pack if vector else 16 * digits %}
{% set q = cr.qf_weights ~ '.L' %}
{% set ds = cr.full_ds ~ '.L' %}
{% set samples = 1 %}
{% macro load_chunk(tag, delta, slot) %}
    {% if wide and ow <= 128 %}
    SET LR12 CR0 ; SET LR13 LR10 ;;
    {% if slot %}INC LR12 {{ [slot, 255] | min }} ;;{% endif %}
    {% if slot > 255 %}INC LR12 {{ slot - 255 }} ;;{% endif %}
    {% if delta >= pitch %}
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR12 ;;
    {% elif delta >= 0 %}
    {% if delta %}INC LR13 {{delta}} ;;{% endif %}
    LD.MULT.CYCLIC LR13 {{cr.in0}} LR12 ;;
    {% else %}
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR12 ;;
    {% endif %}
    {% else %}
    SET LR13 LR7 ; SET LR15 CR0 ; SET LR12 CR0 ;;
    {% if slot %}INC LR12 {{ [slot, 255] | min }} ;;{% endif %}
    {% if slot > 255 %}INC LR12 {{ slot - 255 }} ;;{% endif %}
    {% if delta < 0 %}DEC LR13 {{ -delta }} ;; BLT.S LR13 CR0 zero_{{tag}} ;;{% endif %}
    {% if delta > 0 %}INC LR13 {{delta}} ;;{% endif %}
    BGE.S LR13 {{cr.widths}}.L zero_{{tag}} ;;
    ADD LR13 LR13 LR10 ; LD.MULT.CYCLIC LR13 {{cr.in0}} LR12 ; B loaded_{{tag}} ;;
zero_{{tag}}:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR12 ;;
loaded_{{tag}}:
    {% endif %}
{% endmacro %}

{# A source row contributes one short horizontal dot per output lane.
   Sixteen phases share the same coefficient rows across horizontal blocks. #}
{% macro source(tag) %}
    {% if narrow %}
    {# Only the current input scanline intersects the nonzero coefficients. #}
    ADD LR10 LR8 LR9 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR7 ; SET LR12 LR7 ; SET LR14 LR6 ;;
    DEC LR14 {{ow}} ; SET LR13 LR11 ; LD.MULT R0 LR13 {{cr.weights}} {% if padding %}; DEC LR12 {{padding}}{% endif %} ;;
    {% for phase in range(ow) %}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR14 1 ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, (' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights) if not loop.last else '')}}
    {% endfor %}
    {% else %}
    SET LR10 LR8 ; SET LR13 LR9 ;;
    {% for bit in range(6) %}
    {% if (pitch // (2 ** bit)) % 2 %}ADD LR10 LR10 LR13 ;;{% endif %}
    {% if 2 ** (bit + 1) <= pitch %}ADD LR13 LR13 LR13 ;;{% endif %}
    {% endfor %}
    {% if padding or (vector and pack > 1) %}{{load_chunk(tag ~ 'prev', -1, 0)}}{% endif %}
    {% for j in range(pitch if wide else stride + 1) %}{{load_chunk(tag ~ j, j, 128 * (j + 1))}}{% endfor %}
    SET LR12 CR0 ;; INC LR12 {{128 - padding}} ;;
    {% if vector %}
    {# Align the source with its destination half. The coefficients mask the other half. #}
    SET LR13 LR11 ; SET LR14 LR6 ;;
    DEC LR14 {{ow - 1}} ;;
    {% if pack > 1 %}
    BEQ LR14 CR0 first_half_{{tag}} ;;
    SUB LR12 LR12 LR14 ; INC LR13 {{3 * kw}} ;;
first_half_{{tag}}:
    {% endif %}
    LD.MULT R0 LR13 {{cr.weights}} ;;
    {% for x in range(kw) %}
    {% for d in range(3) %}
    {% set more = x + 1 < kw or d + 1 < 3 %}
    {{digit('R0', 'ACC.ADD', (' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights if more else '') ~ (' ; INC LR12 1' if x > 0 and d == 0 else ''))}}
    {% endfor %}
    {% endfor %}
    {% else %}
phase_block_{{tag}}:
    {% if stride == 2 and ow <= 128 and ow % 16 == 0 %}
    {# A full block has no per-pixel tail check. Preload each digit in
       the preceding multiply word and check the limit once per block. #}
    SET LR13 LR11 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for phase in range(16) %}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR14 1 ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}
    {% if digits == 3 %}{{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}{% endif %}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, (' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights) if not loop.last else ' ; BGE.S LR14 LR6 source_end_' ~ tag)}}
    {% endfor %}
    INC LR12 {{16 * stride}} ; B phase_block_{{tag}} ;;
    {% elif stride == 2 and ow == 14 %}
    SET LR13 LR11 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for phase in range(14) %}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR14 1 ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, (' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights) if not loop.last else ' ; B source_end_' ~ tag)}}
    {% endfor %}
    {% else %}
    SET LR13 LR11 ; SET LR15 LR11 ;;
    LD.MULT R0 LR13 {{cr.weights}} ; INC LR15 {{tap_rows}} ;;
phase_{{tag}}:
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR14 1 ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}
    {% if digits == 3 %}{{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}{% endif %}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR13 1 ; BGE.S LR14 LR6 source_end_' ~ tag)}}
    LD.MULT R0 LR13 {{cr.weights}} ; BLT.S LR13 LR15 phase_{{tag}} ;;
    INC LR12 {{16 * stride}} ; B phase_block_{{tag}} ;;
    {% endif %}
    {% endif %}
    {% endif %}
{% endmacro %}

{% macro digit(reg, acc, other='') %}
    MULT.RC.VV LR12 {{reg}} 0 LR0 {{ds}} {{q}} ; {{acc}}{{other}} ;;
{% endmacro %}

{% macro pixel_row(tag, n) %}
    SET LR8 LR3 ; SET LR11 LR2 ;;
    INC LR6 {{n - 1}} ; INC LR11 3 ;;
ci_{{tag}}:
    SET LR9 LR5 ;;
    {% if padding %}DEC LR9 {{padding}} ;;{% endif %}
    {% if wide %}SET LR15 LR5 ;; INC LR15 {{kh - padding - 1}} ;;{% endif %}
ky_{{tag}}:
    {% if padding %}BLT.S LR9 CR0 skip_{{tag}} ;;{% endif %}
    BGE.S LR9 {{cr.tail_ds}}.H skip_{{tag}} ;;
    {% if not vector and not narrow %}
    SET LR14 LR6 ;; DEC LR14 {{n}} ;;
    {% endif %}
    {{source(tag)}}
    {% if not vector and not narrow %}
skip_{{tag}}:
    B source_end_{{tag}} ;;
source_end_{{tag}}:
    {% else %}
skip_{{tag}}:
    {% endif %}
    {% if wide %}
    INC LR11 {{tap_rows}} ; INC LR9 1 ; BLT.S LR9 LR15 ky_{{tag}} ;;
    {% else %}
    INC LR11 {{tap_rows}} ; INC LR9 1 ; SET LR15 LR5 ;;
    INC LR15 {{kh - padding}} ;;
    BLT.S LR9 LR15 ky_{{tag}} ;;
    {% endif %}
    {% if cin > groups %}
    ADD LR8 LR8 {{cr.plane}} ; ADD LR15 LR3 {{cr.groupstep}} ;;
    BLT.S LR8 LR15 ci_{{tag}} ;;
    {% endif %}
    INC LR6 1 ;;
{% endmacro %}

{% macro store(half, spatial_row=false) %}
    ACTIVATE.QUANTIZE identity {{half}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 {% if spatial_row %}; INC LR5 2{% endif %} ;;
{% endmacro %}

{% macro activate(spatial_loop=false) %}
    {% set oq = cr.qf_out0 ~ '.L' %}
    {% if spatial and samples == 1 %}
    MULT.EE LR14 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{cr.full_ds}}.H {{oq}} {{cr.out0}} LR1 {% if spatial_loop %}; BLT.S LR5 {{cr.limits}}.L row{% else %}; INC LR5 2{% endif %} ;;
    {% else %}
    {% if pipe %}
    SET LR15 LR14 ; SET LR13 CR1 ; SET LR10 CR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    INC LR13 1 ; MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% else %}
    SET LR15 CR0 ; SET LR13 CR1 ; SET LR10 CR0 ;;
    INC LR15 128 ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.EE LR15 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR13 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% endif %}
    {% for outer in range(2 if compact and cout > 120 else 1) %}
    {% for i in range(samples - 1 if spatial else 32 if compact and cout > 120 and outer == 0 else 31) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 {% if loop.last and (not compact or cout <= 120 or outer == 1) %}; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    {% for outer in range(2 if compact and cout > 120 else 1) %}
    {% for i in range(samples if spatial else 32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first and outer == 0 else ''}}
    {%- if not loop.last or (compact and cout > 120 and outer == 0) %} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0
    {%- if spatial_loop and loop.revindex == 2 %} ; INC LR5 2{% endif %}
    {%- elif spatial %} ; ACTIVATE.QUANTIZE identity {{cr.full_ds}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1
    {%- if spatial_loop %} ; BLT.S LR5 {{cr.limits}}.L row{% else %} ; INC LR5 2{% endif %}
    {%- endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endif %}
{% endmacro %}

{# Fixed horizontal offsets let the last products preload the next vertical row.
   At a channel boundary the last two products retire against the old R0/R1
   while the load slot installs the next channel's coefficient rows. #}
{% macro pipelined_rows(chunk, ci, top) %}
    {% set pair = (not chunk or pitch == 3) if tile else chunk %}
    {% for y in range(1 if top else 0, 3) %}
    {% if loop.first %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; INC LR11 1 {% if ci %}; SET LR10 LR8 ; DEC LR9 {{6 if top else 9}}{% endif %} ;;
    {% if pair %}LD.MULT.CYCLIC LR10 {{cr.in0}} LR14 ; INC LR10 1 ;;{% endif %}
    {% endif %}
    {% for x in range(3) %}
    {% set shift = ['LR0', 'LR6', 'LR12'][x] if tile else ['LR12', 'LR14' if chunk else 'LR0', 'LR15' if chunk else 'LR6'][x] %}
    {% set mask = 'LR6' if not tile and not chunk and x == 0 else 'LR0' %}
    {% for d in range(2) %}
    MULT.RC.VE {{shift}} {{'LR9' if d else 'LR13'}} 0 {{mask}} {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if ci == 0 and y == (1 if top else 0) and x == 0 and d == 0 else ''}}
    {%- if y == 2 and x == 2 and ci < 2 %}
    {%- if d %} ; DEC LR13 {{5 if top else 8}} ; INC LR9 1 ; INC LR11 1 ; LD.MULT R1 LR11 {{cr.weights}}
    {%- else %} ; LD.MULT R0 LR11 {{cr.weights}} ; ADD LR8 LR8 {{cr.plane}}
    {%- endif %}
    {%- elif d %} ; INC LR13 1 ; INC LR9 1{% endif %}
     {%- if ci == 2 and y == 2 and x == 2 and d %} ; ACTIVATE.QUANTIZE identity {{cr.widths ~ '.H' if chunk else ds}} {{q}} {{cr.samples}} LR10 {% if tile and not chunk %}; INC LR7 1{% endif %}{% endif %}
    {%- if ci == 2 and y == 2 and x == 1 and not d %} ; SET LR10 CR0{% endif %}
     {%- if ci == 2 and y == 2 and x == 2 and not d %} ; INC LR10 {{32 + 2 * chunk}}{% endif %}
    {%- if y < 2 and x == 2 %}
    {%- if pair or d %} ; INC LR10 {{(1 if d else pitch - 1) if pair else pitch}} ; LD.MULT.CYCLIC LR10 {{cr.in0}} {{'LR14' if pair and d else 'LR0'}}{% endif %}
    {%- endif %}
    ;;
    {% endfor %}
    {% endfor %}
    {% endfor %}
{% endmacro %}

{% macro spatial_half(chunk, top=false) %}
    {# Keep the two adjacent XMEM rows at cyclic offsets 0 and 128. #}
    {% if not pipe %}SET LR14 CR0 ;; INC LR14 128 ;;{% endif %}
    {% if pipe %}
    {% if not chunk %}SET LR11 LR2 ; SET LR8 LR7 ; SET LR10 LR7 ;;{% endif %}
    INC LR11 3 ; LD.MULT R0 LR11 {{cr.weights}} ; SET LR13 CR0 ; {{'SET LR10 LR7' if chunk else 'SET LR9 LR14'}} ;;
    {% else %}
    SET LR8 LR3 ; SET LR11 LR2 ; SET LR13 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    {% for d in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR13 1 {% if not loop.last %}; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    SET LR11 LR13 ;;
    {% endif %}
    {% for ci in range(3 if cin // groups == 3 else 1) %}
    {% if cin // groups != 3 %}
sp_ci_{{chunk}}:
    {% endif %}
    {% if pipe %}
    {% if loop.first %}
    LD.MULT R1 LR11 {{cr.weights}} ; INC LR11 1 ; {{'INC LR9 2 ; INC LR13 3' if top else 'DEC LR9 1'}} ;;
    {% endif %}
    {{pipelined_rows(chunk, ci, top)}}
    {% else %}
    LD.MULT R0 LR11 {{cr.weights}} ; SET LR13 CR0 ; SET LR7 LR5 ; SET LR9 CR1 ;;
    LD.MULT R1 LR11 {{cr.weights}} ; INC LR11 1 ; INC LR9 126 {% if padding %}; DEC LR7 {{padding}}{% endif %} ;;
    ADD LR10 LR7 LR7 ; INC LR11 1 ;;
    {% if tile %}ADD LR10 LR10 LR7 ;;{% endif %}
    ADD LR10 LR10 LR8 ;;
    {% if tile and chunk %}INC LR10 1 ;;{% endif %}
    {% for ky_unroll in range(kh) %}
    {% set lower = padding and ky_unroll < padding %}
    {% set upper = padding and (out0_d2 - 1) * stride - padding + ky_unroll >= in0_d2 %}
    {% if lower %}BLT.S LR7 CR0 sp_skip_{{chunk}}_{{ci}}_{{ky_unroll}} ;;{% endif %}
    {% if upper %}BGE.S LR7 {{cr.tail_ds}}.H sp_skip_{{chunk}}_{{ci}}_{{ky_unroll}} ;;{% endif %}
    {% set pair = (not chunk and kw > 1 + padding) or (chunk and padding) or (tile and kw == 3) %}
    {% if pair %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; SET LR12 {{'LR14' if chunk and not tile else 'CR0'}} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR14 ; INC LR10 1 {% if padding %}; DEC LR12 {{padding}} ; INC LR6 {{padding}}{% endif %} ;;
    {% else %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; SET LR12 CR0 {% if chunk and not tile %}; INC LR10 1{% endif %} ; SET LR6 CR0 ;;
    {% if padding %}DEC LR12 {{padding}} ; INC LR6 {{padding}} ;;{% endif %}
    {% endif %}
    {% for x in range(kw) %}
    {% for d in range(2) %}
    MULT.RC.VE LR12 {{'LR9' if d else 'LR13'}} 0 {{'LR6' if not chunk and x < padding else 'LR0'}} {{ds}} {{q}} ; ACC.ADD {% if d %}; INC LR13 1 ; INC LR9 1{% endif %} {% if x and d == 0 %}; INC LR12 1 {% if not chunk and x <= padding %}; DEC LR6 1 {% endif %}{% endif %} {% if x == kw - 1 and d == 1 and ky_unroll + 1 < kh %}; INC LR10 {{pitch - (1 if pair or (chunk and not tile) else 0)}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% if lower or upper %}B sp_next_{{chunk}}_{{ci}}_{{ky_unroll}} ;;
sp_skip_{{chunk}}_{{ci}}_{{ky_unroll}}:
    INC LR13 {{kw}} ; INC LR9 {{kw}} ; INC LR10 2 ;;
sp_next_{{chunk}}_{{ci}}_{{ky_unroll}}:
    {% endif %}
    {% if padding and not loop.last %}INC LR7 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
    {% if cin // groups == 3 %}
    {% if not pipe and not loop.last %}ADD LR8 LR8 {{cr.plane}} ;;{% endif %}
    {% elif cin > groups %}
    ADD LR8 LR8 {{cr.plane}} ; ADD LR15 LR3 {{cr.groupstep}} ;;
    BLT.S LR8 LR15 sp_ci_{{chunk}} ;;
    {% endif %}
    {% endfor %}
    {# Split the preactivation before crossing the NX8 scratch boundary. #}
    {% set active = cr.widths ~ '.H' if chunk else ds %}
    {% if not pipe %}
    SET LR10 CR0 ;;
    INC LR10 {{32 + 2 * chunk}} ; ACTIVATE.QUANTIZE identity {{active}} {{q}} {{cr.samples}} LR10 ;;
    {% endif %}
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 {% if pipe and not chunk %}; SET LR11 LR2 ; SET LR8 LR7 ; SET LR9 LR14{% endif %} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ; INC LR10 1 {% if chunk %}; SET LR13 CR1{% endif %} {% if not tile %}; {{'SUB' if chunk else 'ADD'}} LR12 LR12 LR14{% endif %} ; ACTIVATE.QUANTIZE identity {{active}} {{q}} {{cr.samples}} LR10 ;;
{% endmacro %}

{% macro spatial_join(first) %}
    DEC LR10 {{2 if first == 33 else 4}} ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 {% if first == 33 %}; INC LR13 1{% endif %} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.STRIDE 16 on off LR0 ; INC LR10 2 ; LD.MULT R0 LR10 {{cr.samples}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.STRIDE 16 on off LR13
    {%- if first == 33 %} ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{cr.full_ds}}.H {{q}} {{cr.samples}} LR10
    {%- else %} ; INC LR10 2 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0{% endif %} ;;
{% endmacro %}

{% macro bias() %}
    SET LR13 LR2 ; SET LR6 CR0 ;;
    LD.MULT R0 LR13 {{cr.weights}} ;;
    {% for d in range(3) %}
    MULT.{{'VE' if compact and cout > 120 and ow <= 8 else 'EE'}} LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro compact_row() %}
    {{bias()}}
    SET LR8 LR3 ; SET LR11 LR2 ; ADD LR7 LR3 {{cr.groupstep}} ;;
    INC LR11 2 ;;
coeff_block:
    LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ; SET LR13 CR0 ;;
    DEC LR13 1 ; INC LR11 1 ; LD.MULT R1 LR11 {{cr.weights}} ; SET LR12 CR0 ;;
    INC LR12 127 ;;
compact_ci:
    SET LR9 LR5 ;;
    {% if padding %}DEC LR9 {{padding}} ;;{% endif %}
    {% for y in range(kh) %}
    {% set lower = y < padding %}
     {% set upper = out0_d2 - 1 - padding + y >= in0_d2 %}
    {% if lower %}BLT.S LR9 CR0 compact_skip_{{y}} ;;{% endif %}
    {% if upper %}BGE.S LR9 {{cr.tail_ds}}.H compact_skip_{{y}} ;;{% endif %}
    ADD LR10 LR8 LR9 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; SET LR14 CR0 ;;
    DEC LR14 {{padding + 1}} ;;
    {% for x in range(kw) %}
    MULT.RC.VE LR14 LR13 {{x + 1}} LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
     MULT.RC.VE LR14 LR12 {{x + 1}} LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR12 1 {% if loop.last %}{% if y + 1 < kh %}; INC LR9 1{% else %}; ADD LR8 LR8 {{cr.plane}} ; BGE.S LR8 LR7 compact_finish{% endif %}{% endif %} ;;
    {% endfor %}
    {% if lower or upper %}
    B compact_next_{{y}} ;;
compact_skip_{{y}}:
     INC LR13 {{kw}} ; INC LR12 {{kw}} {% if y + 1 < kh %}; INC LR9 1{% else %}; ADD LR8 LR8 {{cr.plane}} ; BGE.S LR8 LR7 compact_finish{% endif %} ;;
compact_next_{{y}}:
    {% endif %}
    {% endfor %}
    BLT.S LR13 {{cr.widths}}.H compact_ci ;;
    B coeff_block ;;
compact_finish:
    INC LR11 1 ; SET LR15 CR1 ; LD.MULT R1 LR15 {{cr.weights}} ;;
    {{activate()}}
    {{store(cr.full_ds ~ '.H')}}
    INC LR5 1 ;;
{% endmacro %}

{% macro packed(tag,n,count,half,partial=false) %}
    {{bias()}}
    {% if narrow %}LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ;;{% endif %}
slot_{{tag}}:
    {{pixel_row(tag,n)}}
    {% if ow <= 128 %}INC LR5 {{stride}} ;;{% endif %}
    {% if partial %}BGE.S LR5 {{cr.limits}}.L finish_{{tag}} ;;{% endif %}
    {% if count > 1 %}
    SET LR15 CR0 ;; INC LR15 {{n * count}} ;;
    BLT.S LR6 LR15 slot_{{tag}} ;;
    {% endif %}
finish_{{tag}}:
    {{activate()}}
    {% if partial %}
    BGE.S LR5 {{cr.limits}}.L short_{{tag}} ;;
    {{store(half)}}
    B stored_{{tag}} ;;
short_{{tag}}:
    {{store(cr.tail_ds ~ '.L')}}
stored_{{tag}}:
    {% else %}
    {{store(half)}}
    {% endif %}
{% endmacro %}

{% macro spatial_row(top=false) %}
    {{spatial_half(0, top)}}
    {{spatial_half(1, top)}}
    {{spatial_join(33)}}
    {{spatial_join(32)}}
    {% if pipe %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; SET LR13 LR2 ; LD.MULT R0 LR13 {{cr.weights}} ; INC LR1 1 ; INC LR7 {{2 if top else 2 * pitch - (1 if tile else 0)}} ;;
    {% for d in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD {% if not loop.last %}; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% else %}; LD.MULT R1 LR6 {{cr.weights}} {% if not top %}; INC LR5 2{% endif %}{% endif %} ;;
    {% endfor %}
    {% endif %}
    {{activate(not top)}}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ; INC LR2 5 ;;
    DEC LR1 1 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    {% if narrow %}
    SET LR7 CR0 ;; INC LR7 128 ;;
    {% endif %}
    {% if compact %}SET LR15 {{cr.widths}}.L ; LD.MASK LR15 CR0 ;;{% endif %}
    SET LR15 CR1 ; LD.MULT R1 LR15 {{cr.weights}} ; SET LR4 CR0 ;;
    {% if pipe %}
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR12 CR0 ;;
    INC LR14 128 ; INC LR15 129 ; {{'INC LR12 2' if tile else 'DEC LR12 1'}} ;;
    {% endif %}
group:
    {% if not narrow %}SET LR7 CR0 ;{% endif %} SET LR5 CR0 ;;
    {% if pipe %}SET LR7 LR3 ; SET LR6 CR1 ;;{% endif %}
    {% if pipe and not tile %}
    {# Peel the padded top row so the interior stencil needs no tap guards. #}
    {{spatial_row(true)}}
    {% if out0_d2 == 1 %}B channel_done ;;{% endif %}
    {% endif %}
 row:
    {% if spatial %}
    {{spatial_row()}}
    {% elif compact %}
    {{compact_row()}}
    {% elif ow > 128 %}
    SET LR7 CR0 ;;
chunk:
    {{packed('full',128,1,cr.full_ds ~ '.H')}}
    INC LR7 {{stride}} ;;
    BLT.S LR7 {{cr.widths}}.H chunk ;;
    {{packed('last',(ow - 1) % 128 + 1,1,cr.tail_ds ~ '.L')}}
    INC LR5 {{stride}} ;;
    {% else %}
    {{packed('all',ow,pack,cr.full_ds ~ '.H',out0_d2 % pack != 0)}}
    {% endif %}
    {% if not spatial %}BLT.S LR5 {{cr.limits}}.L row ;;{% endif %}
channel_done:
    SET LR2 LR11 ; BGE.S LR11 {{cr.weight_end}} done ;;
    {# The output channel counter is separate from the bias/clamp index. #}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.limits}}.H group ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ; B group ;;
done:
    HALT ;;
