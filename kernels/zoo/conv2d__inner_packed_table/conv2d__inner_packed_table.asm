{% set pitch = (in0_d3 + 127) // 128 %}
{% set ip = [1, 128 // in0_d3] | max %}
{% set ow = out0_d3 %}
{% set pack = [1, 128 // ow] | max %}
{% set center_vector = ip > 1 and cin == groups == cout and stride == 1 and ow == in0_d3 and out0_d2 == in0_d2 and padding <= 3 and -3 <= kw - 1 - padding <= 3 and padding < kh %}
{% set vector = ip == 1 and stride == 1 and ow <= 128 and ow % 64 == 0 and kw - padding <= 4 %}
{% set wide = stride == 2 and 64 < ow <= 128 and pitch == 2 and kw <= 4 and kw - padding <= 4 %}
{% set spatial = wide and kw <= 3 and 2 * ow <= in0_d3 %}
{% set stencil = spatial and kh == 3 and kw == 3 and padding <= 1 and cin // groups == 3 and (out0_d2 - 1) * stride - padding + kh <= in0_d2 %}
{# Short horizontal dots use two coefficient rows on the wide stride-two
   path; bias and the other paths retain all three residual digits. #}
{% set digits = 2 if wide else 3 %}
{% set pd = 9 if ip > 1 and stride == 2 else 3 %}
{% set tap_rows = pd if ip > 1 else 3 * kw * pack if vector else 16 * digits %}
{% set q = cr.qf_weights ~ '.L' %}
{% set ds = cr.full_ds ~ '.L' %}
{% set dense = not center_vector and in0_d3 in [16, 32, 64] and ow == in0_d3 and out0_d2 == in0_d2 and kh == kw == 3 and padding == stride == 1 %}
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
{% macro source(tag,n) %}
    {% if ip > 1 %}
    {# Address the packed source row in place; LR13 is its spatial slot. #}
    SET LR10 LR8 ; SET LR13 LR9 ; SET LR15 CR0 ;;
    INC LR15 {{ip}} ; SET LR12 CR0 ;;
    BLT.S LR13 LR15 input_slot_{{tag}} ;;
packed_address_{{tag}}:
    SUB LR13 LR13 LR15 ; INC LR10 1 ;;
    BGE.S LR13 LR15 packed_address_{{tag}} ;;
input_slot_{{tag}}:
    LD.MULT R0 LR10 {{cr.in0}} ;;
    {% for bit in range(7) %}
    {% if (in0_d3 // (2 ** bit)) % 2 %}ADD LR12 LR12 LR13 ;;{% endif %}
    {% if 2 ** (bit + 1) <= in0_d3 %}ADD LR13 LR13 LR13 ;;{% endif %}
    {% endfor %}
    {% for batch in range(pd // 3) %}
    SET LR13 CR0 ; SET LR10 LR11 ;;
    {% if batch %}INC LR10 {{3 * batch}} ;;{% endif %}
    LD.MULT.CYCLIC LR10 {{cr.weights}} LR13 ;;
    {% for d in range(2) %}
    LD.MULT.CYCLIC LR10 {{cr.weights}} LR13 ; INC LR10 1 ; INC LR13 128 ;;
    {% endfor %}
    {% for x in range(kw) %}
    {% set dx = x - padding %}
    {% set lo = [0, (stride - 1 - dx) // stride] | max %}
    {% set hi = [ow, (in0_d3 - 1 - dx) // stride + 1] | min %}
    {% if lo < hi %}
    SET LR14 LR6 ; SET LR10 LR6 ; SET LR15 LR12 ;;
    DEC LR14 {{n - lo}} {% if n > hi %}; DEC LR10 {{n - hi}}{% endif %} ;;
    {% set start = (lo - 1) * stride + dx %}
    {% if start %}{{'INC' if start > 0 else 'DEC'}} LR15 {{start|abs}} ;;{% endif %}
    SET LR13 LR7 ;;
    {% if x %}INC LR13 {{x if x < 4 else 13}} ;;{% endif %}
tap_{{tag}}_{{batch}}_{{x}}:
    MULT.RC.VE LR13 LR15 0 LR0 {{cr.widths}}.H {{q}} ; AGG.SUM LR14 {{cr.widths}}.H ; INC LR14 1 ; SUB LR13 LR13 LR7 ; INC LR15 {{stride}} ;;
    MULT.RC.VE LR13 LR15 0 LR0 {{cr.widths}}.H {{q}} ; AGG.SUM LR14 {{cr.widths}}.H ; INC LR13 128 ;;
    MULT.RC.VE LR13 LR15 0 LR0 {{cr.widths}}.H {{q}} ; AGG.SUM LR14 {{cr.widths}}.H ; INC LR13 128 ; BLT.S LR14 LR10 tap_{{tag}}_{{batch}}_{{x}} ;;
    {% endif %}
    {% endfor %}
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
    INC LR6 {{n - 1}} ; INC LR11 {{pd}} ;;
ci_{{tag}}:
    SET LR9 LR5 ;;
    {% if padding %}DEC LR9 {{padding}} ;;{% endif %}
    {% if wide %}SET LR15 LR5 ;; INC LR15 {{kh - padding - 1}} ;;{% endif %}
ky_{{tag}}:
    {% if center_vector %}BEQ LR9 LR5 skip_{{tag}} ;;{% endif %}
    {% if padding %}BLT.S LR9 CR0 skip_{{tag}} ;;{% endif %}
    BGE.S LR9 {{cr.tail_ds}}.H skip_{{tag}} ;;
    {% if not vector %}
    SET LR14 LR6 ;; DEC LR14 {{n}} ;;
    {% endif %}
    {{source(tag,n)}}
    {% if not vector and ip == 1 %}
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

{% macro store(half) %}
    ACTIVATE.QUANTIZE identity {{half}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}

{% macro activate() %}
    {% set ds = cr.full_ds ~ '.H' if dense else ds %}
    {% set oq = cr.qf_out0 ~ '.L' %}
    SET LR15 CR0 ; SET LR13 CR1 ; SET LR10 CR0 ;;
    INC LR15 128 ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.EE LR15 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR13 1 ;;
    {% if in0_d3 <= 7 %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR13 2 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; DEC LR13 2 ; LD.MULT R0 LR13 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    SET LR15 CR0 ;;
    INC LR15 16 ;;
    {% for bit in range(8) %}ADD LR15 LR15 LR15 ;;{% endfor %}
    DEC LR15 2 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR15 sample ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum_samples:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR15 sum_samples ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
    {% else %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% for i in range(7 if spatial else 31) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% endfor %}
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    {% for i in range(8 if spatial else 32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0{% endif %} ;;
    {% endfor %}
    {% endif %}
{% endmacro %}

{% macro spatial_half(chunk) %}
    {# Keep the two adjacent XMEM rows at cyclic offsets 0 and 128. #}
    SET LR8 LR3 ; SET LR11 LR2 ; SET LR13 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    {% for d in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR13 1 {% if not loop.last %}; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    SET LR11 LR13 ;;
{% for ci_unroll in range(3 if cin // groups == 3 else 1) %}
{% if cin // groups != 3 %}
sp_ci_{{chunk}}:
{% endif %}
    LD.MULT R0 LR11 {{cr.weights}} ; SET LR13 CR0 ; SET LR7 LR5 ; SET LR9 CR1 ;;
    LD.MULT R1 LR11 {{cr.weights}} ; INC LR11 1 ; INC LR9 126 {% if padding %}; DEC LR7 {{padding}}{% endif %} ;;
    ADD LR10 LR7 LR7 ; INC LR11 1 ;;
    ADD LR10 LR10 LR8 ;;
    {% for ky_unroll in range(kh) %}
    {% set lower = padding and ky_unroll < padding %}
    {% set upper = padding and (out0_d2 - 1) * stride - padding + ky_unroll >= in0_d2 %}
    {% if lower %}BLT.S LR7 CR0 sp_skip_{{chunk}}_{{ci_unroll}}_{{ky_unroll}} ;;{% endif %}
    {% if upper %}BGE.S LR7 {{cr.tail_ds}}.H sp_skip_{{chunk}}_{{ci_unroll}}_{{ky_unroll}} ;;{% endif %}
    {% if (not chunk and kw > 1 + padding) or (chunk and padding) %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; SET LR12 {{'LR14' if chunk else 'CR0'}} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR14 ; INC LR10 1 {% if padding %}; DEC LR12 {{padding}} ; INC LR6 {{padding}}{% endif %} ;;
    {% else %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; SET LR12 CR0 {% if chunk %}; INC LR10 1{% endif %} ; SET LR6 CR0 ;;
    {% if padding %}DEC LR12 {{padding}} ; INC LR6 {{padding}} ;;{% endif %}
    {% endif %}
    {% for x in range(kw) %}
    {% for d in range(2) %}
    MULT.RC.VE LR12 {{'LR9' if d else 'LR13'}} 0 {{'LR6' if not chunk and x < padding else 'LR0'}} {{ds}} {{q}} ; ACC.ADD {% if d %}; INC LR13 1 ; INC LR9 1{% endif %} {% if x and d == 0 %}; INC LR12 1 {% if not chunk and x <= padding %}; DEC LR6 1 {% endif %}{% endif %} {% if x == kw - 1 and d == 1 and ky_unroll + 1 < kh %}; INC LR10 {{2 if not chunk and kw <= 1 + padding else 1}}{% elif not padding and cin // groups == 3 and ci_unroll == 2 and ky_unroll == kh - 1 and x == kw - 1 and d == 1 %}; SET LR10 CR0{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% if lower or upper %}B sp_next_{{chunk}}_{{ci_unroll}}_{{ky_unroll}} ;;
sp_skip_{{chunk}}_{{ci_unroll}}_{{ky_unroll}}:
    INC LR13 {{kw}} ; INC LR9 {{kw}} ; INC LR10 2 ;;
sp_next_{{chunk}}_{{ci_unroll}}_{{ky_unroll}}:
    {% endif %}
    {% if padding and not loop.last %}INC LR7 1 ;;{% endif %}
    {% endfor %}
    {% if cin > groups %}
    {% if cin // groups == 3 %}
    {% if not loop.last %}ADD LR8 LR8 {{cr.plane}} ;;{% endif %}
    {% else %}
    ADD LR8 LR8 {{cr.plane}} ; ADD LR15 LR3 {{cr.groupstep}} ;;
    BLT.S LR8 LR15 sp_ci_{{chunk}} ;;
    {% endif %}
    {% endif %}
    {% endfor %}
    {# Split the preactivation before crossing the NX8 scratch boundary. #}
    {% set active = cr.widths ~ '.H' if chunk else ds %}
    {% if padding or cin // groups != 3 %}SET LR10 CR0 ;;{% endif %}
    INC LR10 {{32 + 2 * chunk}} ; ACTIVATE.QUANTIZE identity {{active}} {{q}} {{cr.samples}} LR10 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ; INC LR10 1 {% if chunk %}; SET LR12 CR0{% endif %} ; ACTIVATE.QUANTIZE identity {{active}} {{q}} {{cr.samples}} LR10 ;;
{% endmacro %}

{% macro stencil_half(chunk) %}
    SET LR13 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ; SET LR8 LR3 ;;
    {% for d in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR13 1 {% if not loop.last %}; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    SET LR11 LR13 ; ADD LR8 LR8 LR5 ;;
    ADD LR8 LR8 LR5 ; SET LR6 CR1 ;;
    {% if padding %}DEC LR8 2 ;;{% endif %}
    {% for c in range(3) %}
    LD.MULT R0 LR11 {{cr.weights}} ; SET LR13 CR0 ; SET LR9 LR14 ; SET LR10 LR8 ;;
    LD.MULT R1 LR11 {{cr.weights}} ; INC LR11 1 ; DEC LR9 1 {% if chunk and not padding %}; INC LR10 1{% endif %} ;;
    {% for y in range(3) %}
    {% if padding and y == 0 %}
    BNE LR5 CR0 stencil_top_{{chunk}}_{{c}} ;;
    INC LR10 2 ; INC LR13 3 ; INC LR9 3 ; B stencil_next_{{chunk}}_{{c}} ;;
stencil_top_{{chunk}}_{{c}}:
    {% endif %}
    {% if not chunk or padding %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; SET LR12 {{'LR14' if chunk else 'CR0'}} ; {% if y == 1 %}INC LR11 1{% endif %} ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR14 ; INC LR10 1 {% if padding %}; DEC LR12 1{% endif %} ;;
    {% else %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; SET LR12 CR0 {% if y == 1 %}; INC LR11 1{% endif %} ;;
    {% endif %}
    {% for x in range(3) %}
    {% for d in range(2) %}
    MULT.RC.VE LR12 {{'LR9' if d else 'LR13'}} 0 {{'LR6' if padding and not chunk and not x else 'LR0'}} {{ds}} {{q}} ; ACC.ADD {% if d %}; INC LR13 1 ; INC LR9 1{% elif x %}; INC LR12 1{% endif %}{% if d and x == 2 and y < 2 %}; INC LR10 {{2 if chunk and not padding else 1}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% if padding and y == 0 %}
stencil_next_{{chunk}}_{{c}}:
    {% endif %}
    {% endfor %}
    {% if not loop.last %}ADD LR8 LR8 {{cr.plane}} ;;{% endif %}
    {% endfor %}
    {% set active = cr.widths ~ '.H' if chunk else ds %}
    SET LR10 CR0 ;;
    INC LR10 {{32 + 2 * chunk}} ; ACTIVATE.QUANTIZE identity {{active}} {{q}} {{cr.samples}} LR10 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ; INC LR10 1 {% if chunk %}; SET LR12 CR0{% endif %} ; ACTIVATE.QUANTIZE identity {{active}} {{q}} {{cr.samples}} LR10 ;;
{% endmacro %}

{% macro spatial_join(first) %}
    SET LR10 CR0 {% if first == 33 %}; INC LR12 2{% endif %} ;;
    INC LR10 {{first}} ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.STRIDE 16 on off LR0 ; INC LR10 2 ; LD.MULT R0 LR10 {{cr.samples}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.STRIDE 16 on off LR12 ;;
{% endmacro %}

{% macro packed_center() %}
    {# The center vertical tap uses the same packed row on both sides.
       Coefficient lanes cut horizontal edges at each logical row boundary. #}
    SET LR10 LR1 ; SET LR12 CR0 ; SET LR13 LR2 ;;
    INC LR10 1 ; INC LR12 128 ; INC LR13 {{3 + 3 * kh}} ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR12 ;;
    {% if padding %}DEC LR12 {{padding}} ; {% endif %}LD.MULT R0 LR13 {{cr.weights}} ;;
    {% for x in range(kw) %}
    {% for d in range(3) %}
    {{digit('R0', 'ACC.ADD', (' ; INC LR12 1' if x and d == 0 else '') ~ (' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights if x + 1 < kw or d + 1 < 3 else ''))}}
    {% endfor %}
    {% endfor %}
{% endmacro %}

{% macro dense_row() %}
    {# Each cyclic window covers a packed destination row, including the
       vertical tap's spill into the preceding or following source row. #}
    SET LR11 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ; SET LR6 CR0 ;;
    {% for d in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR11 1 {% if not loop.last %}; LD.MULT R0 LR11 {{cr.weights}}{% endif %}{% if loop.first %}; DEC LR6 1{% endif %} ;;
    {% endfor %}
    ADD LR8 LR3 LR7 ;;
    ADD LR9 LR8 {{cr.groupstep}} ;;
dense_ci:
    SET LR14 CR0 ; SET LR10 LR8 ; SET LR15 LR5 ;;
    INC LR14 128 ; DEC LR10 1 ; BEQ LR5 CR0 dense_top ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR14 ; B dense_current ;;
dense_top:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR14 ;;
dense_current:
    INC LR14 128 ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR14 ; INC LR15 {{pack}} ;;
    INC LR14 128 ; INC LR10 2 ; BGE.S LR15 {{cr.tail_ds}}.H dense_bottom ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR14 ; B dense_taps ;;
dense_bottom:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR14 ;;
dense_taps:
    SET LR12 CR0 ; SET LR14 CR1 ; SET LR15 CR1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    INC LR12 {{255 - ow}} ; INC LR15 1 ;;
    {% for y in range(3) %}
    {% for d in range(3) %}
    {% for x in range(3) %}
    MULT.RC.VE LR12 {{['LR0','LR14','LR15'][x]}} 0 {{['LR14','LR0','LR6'][x]}} {{ds}} {{q}} ; ACC.ADD
    {% if x %}; INC LR12 1{% elif d %}; DEC LR12 2{% elif y %}; INC LR12 {{ow - 2}}{% endif %}
    {% if x == 2 %}; INC LR11 1 {% if y < 2 or d < 2 %}; LD.MULT R0 LR11 {{cr.weights}}{% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endfor %}
    ADD LR8 LR8 {{cr.plane}} ;;
    BLT.S LR8 LR9 dense_ci ;;
    INC LR5 {{pack}} ; INC LR7 1 ;;
    {{activate()}}
    {% if out0_d2 % pack %}
    BGE.S LR5 {{cr.limits}}.L dense_tail ;;
    {{store(cr.full_ds ~ '.H')}}
    B row ;;
dense_tail:
    {{store(cr.tail_ds ~ '.L')}}
    {% else %}
    {{store(cr.full_ds ~ '.H')}}
    {% endif %}
{% endmacro %}

{% macro packed(tag,n,count,half,partial=false) %}
    SET LR13 LR2 ; SET LR6 CR0 ;;
    LD.MULT R0 LR13 {{cr.weights}} ;;
    {% for d in range(pd) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if center_vector %}{{packed_center()}}{% endif %}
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

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ; INC LR2 6 ;;
    DEC LR1 1 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    SET LR15 CR1 ; LD.MULT R1 LR15 {{cr.weights}} ; SET LR4 CR0 ;;
    {% if spatial %}
    SET LR14 CR0 ;; INC LR14 128 ;;
    {% endif %}
group:
    SET LR7 CR0 ; SET LR5 CR0 ;;
    {% if ip > 1 and not dense %}INC LR7 128 ;; INC LR7 128 ;;{% endif %}
row:
    {% if dense %}
    {{dense_row()}}
    {% elif spatial %}
    {% if stencil %}
    {{stencil_half(0)}}
    {{stencil_half(1)}}
    {% else %}
    {{spatial_half(0)}}
    {{spatial_half(1)}}
    {% endif %}
    {{spatial_join(33)}}
    INC LR10 1 ; ACTIVATE.QUANTIZE identity {{cr.full_ds}}.H {{q}} {{cr.samples}} LR10 ;;
    {{spatial_join(32)}}
    INC LR10 2 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; SET LR15 CR1 ; LD.MULT R1 LR15 {{cr.weights}} ;;
    {% if act_out0 == 'hardswish' %}
    {# Clamp the negative tail before the hardswish LUT; its endpoint
       extrapolation would otherwise turn large negatives nonzero. #}
    MULT.EE LR14 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{cr.full_ds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR5 2 ;;
    {% else %}
    {{activate()}}
    {{store(cr.full_ds ~ '.H')}}
    INC LR5 2 ;;
    {% endif %}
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
    BLT.S LR5 {{cr.limits}}.L row ;;
    {% if center_vector %}INC LR11 {{3 * kw}} ;;{% endif %}
    SET LR2 LR11 ; BGE.S LR11 {{cr.weight_end}} done ;;
    {# The output channel counter is separate from the bias/clamp index. #}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.limits}}.H group ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ; B group ;;
done:
    HALT ;;
