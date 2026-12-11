{# Run the inherited row stencil on columns instead: local x is model y. #}
{% set pitch = (in0_d2 + 127) // 128 %}
{% set ow = out0_d2 %}
{% set kw, kh = kh, kw %}
{% set pack = 1 %}
{% set ox = (ow + 127) // 128 %}
{% set vector = stride == 1 and 8 <= ow <= 128 and kw - padding <= 4 %}
{% set wide = stride == 2 and 64 < ow <= 128 and 2 <= pitch <= 3 and kw <= 4 and kw - padding <= 4 %}
{% set spatial = wide and kw <= 3 and 2 * ow <= in0_d2 %}
{# Short horizontal dots use two coefficient rows on the wide stride-two
   path; bias and the other paths retain all three residual digits. #}
{% set digits = 2 if wide else 3 %}
{% set phases = [16, ow] | min %}
{% set tap_rows = 3 * kw * pack if vector else phases * digits %}
{% set q = cr.qf_weights ~ '.L' %}
{% set ds = cr.full_ds ~ '.L' %}
{% macro constant(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for byte in range(3, -1, -1) %}
    {% if value >= 256 ** (byte + 1) %}
    {% for bit in range(8) %}ADD {{reg}} {{reg}} {{reg}} ;;{% endfor %}
    {% endif %}
    {% set digit = (value // 256 ** byte) % 256 %}
    {% if digit %}INC {{reg}} {{digit}} ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro row_address(y) %}
    {% set step = pitch * cin %}
    SET LR10 LR8 ; SET LR13 {{y}} ;;
    {% for bit in range(16) %}
    {% if (step // (2 ** bit)) % 2 %}ADD LR10 LR10 LR13 ;;{% endif %}
    {% if 2 ** (bit + 1) <= step %}ADD LR13 LR13 LR13 ;;{% endif %}
    {% endfor %}
{% endmacro %}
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
    {{row_address('LR9')}}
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
    {% if ow < 16 or (stride == 2 and ow <= 128 and ow % 16 == 0) %}
    {# A full block has no per-pixel tail check. Preload each digit in
       the preceding multiply word and check the limit once per block. #}
    SET LR13 LR11 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for phase in range(phases) %}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR14 1 ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}
    {% if digits == 3 %}{{digit('R0', 'AGG.SUM LR14 ' ~ ds, ' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights)}}{% endif %}
    {{digit('R0', 'AGG.SUM LR14 ' ~ ds, (' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights) if not loop.last else (' ; BGE.S LR14 LR6 source_end_' ~ tag if ow >= 16 else ''))}}
    {% endfor %}
    {% if ow >= 16 %}INC LR12 {{16 * stride}} ; B phase_block_{{tag}} ;;{% endif %}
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
ky_{{tag}}:
    {% if padding %}BLT.S LR9 CR0 skip_{{tag}} ;;{% endif %}
    BGE.S LR9 {{cr.tail_ds}}.H skip_{{tag}} ;;
    {% if not vector %}
    SET LR14 LR6 ;; DEC LR14 {{n}} ;;
    {% endif %}
    {{source(tag)}}
    {% if not vector %}
skip_{{tag}}:
    B source_end_{{tag}} ;;
source_end_{{tag}}:
    {% else %}
skip_{{tag}}:
    {% endif %}
    INC LR11 {{tap_rows}} ; INC LR9 1 ; SET LR15 LR5 ;;
    {% if kh > padding %}INC LR15 {{kh - padding}} ;;{% elif kh < padding %}DEC LR15 {{padding - kh}} ;;{% endif %}
    BLT.S LR9 LR15 ky_{{tag}} ;;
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
    {% set oq = cr.qf_out0 ~ '.L' %}
    SET LR15 CR0 ; SET LR13 CR1 ; SET LR10 CR0 ;;
    INC LR15 128 ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.EE LR15 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR13 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% for i in range(31) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% endfor %}
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    {% for i in range(32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro spatial_half(chunk) %}
    SET LR8 LR3 ; SET LR11 LR2 ; SET LR13 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    {% for d in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR13 1 {% if not loop.last %}; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    SET LR11 LR13 ; SET LR7 LR5 ;;
    {% if padding %}DEC LR7 {{padding}} ;;{% endif %}
    {{row_address('LR7')}}
    {% if chunk %}INC LR10 1 ;;{% endif %}
    SET LR8 LR10 ; SET LR9 CR0 ;;
{% if cin == 3 and groups == 1 %}{% set copies = 3 %}{% else %}{% set copies = 1 %}{% endif %}
sp_ci_{{chunk}}:
    {% for ci_unroll in range(copies) %}
    SET LR7 LR5 ; SET LR14 LR8 ;;
    {% if padding %}DEC LR7 {{padding}} ;;{% endif %}
    {% for ky_unroll in range(kh) %}
    {% if padding %}BLT.S LR7 CR0 sp_skip_{{chunk}}_{{ci_unroll}}_{{ky_unroll}} ;;
    BGE.S LR7 {{cr.tail_ds}}.H sp_skip_{{chunk}}_{{ci_unroll}}_{{ky_unroll}} ;;{% endif %}
    SET LR10 LR14 ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; SET LR12 CR0 ;;
    {% if chunk + 1 < pitch and kw > 1 + padding %}
    INC LR10 1 ; SET LR12 CR1 ;;
    INC LR12 127 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR12 ;;
    SET LR12 CR0 ;;
    {% elif chunk and padding %}
    DEC LR10 1 ; SET LR12 CR1 ;;
    INC LR12 255 ;;
    INC LR12 128 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR12 ;;
    SET LR12 CR0 ;;
    {% endif %}
    SET LR6 CR0 ;;
    {% if padding %}DEC LR12 {{padding}} ; INC LR6 {{padding}} ;;{% endif %}
    LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for x in range(kw) %}
    {% for d in range(2) %}
    MULT.RC.VV LR12 R0 0 {{'LR6' if not chunk and x < padding else 'LR0'}} {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 {% if x + 1 < kw or d == 0 %}; LD.MULT R0 LR11 {{cr.weights}}{% endif %} {% if x and d == 0 %}; INC LR12 1 {% if not chunk and x <= padding %}; DEC LR6 1 {% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% if padding %}B sp_next_{{chunk}}_{{ci_unroll}}_{{ky_unroll}} ;;
sp_skip_{{chunk}}_{{ci_unroll}}_{{ky_unroll}}:
    INC LR11 {{2 * kw}} ;;
sp_next_{{chunk}}_{{ci_unroll}}_{{ky_unroll}}:
    {% endif %}
    {% if not loop.last %}
    {% if pitch * cin <= 255 %}
    INC LR7 1 ; INC LR14 {{pitch * cin}} ;;
    {% else %}
    {{constant('LR10', pitch * cin)}}
    INC LR7 1 ; ADD LR14 LR14 LR10 ;;
    {% endif %}
    {% endif %}
    {% endfor %}
    {% if copies > 1 and not loop.last %}
    ADD LR8 LR8 {{cr.plane}} ;;
    {% elif copies == 1 and cin > groups %}
    ADD LR8 LR8 {{cr.plane}} ; ADD LR9 LR9 {{cr.plane}} ; BLT.S LR9 {{cr.groupstep}} sp_ci_{{chunk}} ;;
    {% endif %}
    {% endfor %}
    {# Split the preactivation before crossing the NX8 scratch boundary. #}
    {% set active = cr.widths ~ '.H' if chunk else ds %}
    SET LR10 CR0 ;;
    INC LR10 {{32 + 2 * chunk}} ; ACTIVATE.QUANTIZE identity {{active}} {{q}} {{cr.samples}} LR10 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{active}} {{q}} {{cr.samples}} LR10 ;;
{% endmacro %}

{% macro spatial_join(first) %}
    SET LR10 CR0 ;;
    INC LR10 {{first}} ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.STRIDE 16 on off LR0 ; INC LR10 2 ; LD.MULT R0 LR10 {{cr.samples}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.STRIDE 16 on off LR12 ;;
{% endmacro %}

{% macro packed(tag,n,count,half,partial=false) %}
    SET LR13 LR2 ; SET LR6 CR0 ;;
    LD.MULT R0 LR13 {{cr.weights}} ;;
    {% for d in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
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
    SET LR3 CR0 ; SET LR15 CR0 ; INC LR2 5 ;;
    DEC LR1 1 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    SET LR15 CR1 ; LD.MULT R1 LR15 {{cr.weights}} ; SET LR4 CR0 ;;
group:
    SET LR7 CR0 ; SET LR5 CR0 ;;
row:
    {% if spatial %}
    {{spatial_half(0)}}
    {{spatial_half(1)}}
    SET LR12 CR1 ;;
    INC LR12 1 ;;
    {{spatial_join(33)}}
    INC LR10 1 ; ACTIVATE.QUANTIZE identity {{cr.full_ds}}.H {{q}} {{cr.samples}} LR10 ;;
    {{spatial_join(32)}}
    INC LR10 2 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
    {{activate()}}
    {{store(cr.full_ds ~ '.H')}}
    INC LR5 2 ;;
    {% elif ow > 128 %}
    SET LR7 CR0 ;;
chunk:
    {{packed('full',128,1,cr.full_ds ~ '.H')}}
    INC LR7 {{stride}} ;;
    BLT.S LR7 {{cr.widths}}.H chunk ;;
    {{packed('last',(ow - 1) % 128 + 1,1,cr.tail_ds ~ '.L')}}
    INC LR5 {{stride}} ;;
    {% else %}
    {{packed('all',ow,pack,cr.full_ds ~ '.H')}}
    {% endif %}
    {% if (cout - 1) * ox <= 255 %}
    {% if cout > 1 %}INC LR1 {{(cout - 1) * ox}} ;{% endif %} BLT.S LR5 {{cr.limits}}.L row ;;
    {% else %}
    {{constant('LR15', (cout - 1) * ox)}}
    ADD LR1 LR1 LR15 ; BLT.S LR5 {{cr.limits}}.L row ;;
    {% endif %}
    SET LR2 LR11 ; BGE.S LR11 {{cr.weight_end}} done ;;
    {{constant('LR15', (out0_d3 * cout - 1) * ox)}}
    SUB LR1 LR1 LR15 ;;
    {# The output channel counter is separate from the bias/clamp index. #}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.limits}}.H group ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ; B group ;;
done:
    HALT ;;
