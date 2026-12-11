{% set pitch = (in0_d3 + 127) // 128 %}
{% set ow = out0_d3 %}
{% set ip = [1, 128 // in0_d3] | max %}
{% set pack = 1 if ip > 1 else [2, [1, 128 // ow] | max] | min %}
{% set packed_dw = ip > 1 and cin == groups == cout %}
{% set correct_curve = packed_dw and stride == 2 and in0_d3 <= 32 %}
{% set fast = stride == 2 and ow == 64 and cin == groups == cout and 127 <= in0_d3 <= 130 and kw <= 3 and padding <= 1 and out0_d2 % 2 == 0 %}
{% set vector = ip == 1 and stride == 1 and ow <= 128 and ow % 64 == 0 and kw - padding <= 4 %}
{# Use a shorter LUT sweep for the even-column depthwise path. #}
{% set sweep_samples = 128 if packed_dw and stride == 1 and in0_d3 > 7 else 8 if fast else 16 if vector and cin == groups == cout and ow == 128 else 32 %}
{% set wide = stride == 2 and 64 < ow <= 128 and pitch == 2 and kw <= 4 and kw - padding <= 4 %}
{# Short horizontal dots use two coefficient rows on the wide stride-two
   path; bias and the other paths retain all three residual digits. #}
{% set digits = 2 if wide else 3 %}
{% set tap_rows = 3 if ip > 1 else 3 * kw if fast else 3 * kw * pack if vector else 16 * digits %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full_ds ~ '.L' %}
{% set scratch_base = 32 + (2 if fast else 0) + (4064 if ip > 1 else 0) %}
{% macro load_chunk(tag, delta, slot) %}
    {% if ow <= 128 %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    {% if slot %}INC LR12 {{ [slot, 255] | min }} ;;{% endif %}
    {% if slot > 255 %}INC LR12 {{ slot - 255 }} ;;{% endif %}
    {% if 0 <= delta < pitch %}
    {% if delta %}INC LR13 {{delta}} ;;{% endif %}
    ADD LR13 LR13 LR10 ; LD.MULT.CYCLIC LR13 {{cr.in0}} LR12 ;;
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
{% macro shift(reg, value) %}
    {% if value %}{{ 'INC' if value > 0 else 'DEC' }} {{reg}} {{value|abs}} ;;{% endif %}
{% endmacro %}

{# The fast path accumulates shifted source vectors. The scalar fallback
   shares sixteen phase coefficient rows across horizontal blocks. #}
{% macro source(tag) %}
    {% if fast %}
    SET LR13 LR11 ; SET LR12 CR0 ; ADD LR10 LR8 LR9 ;;
    {% if pitch == 2 %}ADD LR10 LR10 LR9 ; SET LR14 CR0 ;; INC LR14 255 ;; INC LR14 1 ;;{% endif %}
    INC LR12 128 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR12 ;;
    {% if pitch == 2 %}INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR14 ;;{% endif %}
    {% if padding %}DEC LR12 1 ; SET LR15 CR1 ;;{% endif %}
    LD.MULT R0 LR13 {{cr.weights}} ;;
    {% for x in range(kw) %}
    {% for d in range(3) %}
    {% set more = x + 1 < kw or d + 1 < 3 %}
    MULT.RC.VV LR12 R0 0 {{'LR15' if x < padding else 'LR0'}} {{ds}} {{q}} ; ACC.ADD
      {% if more %} ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% endif %}
      {% if d == 2 and more %} ; INC LR12 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% elif ip > 1 %}
    SET LR10 LR8 ; SET LR13 LR9 ; SET LR15 CR0 ;;
    INC LR15 {{ip}} ;;
    BLT.S LR13 LR15 input_slot_{{tag}} ;;
input_row_{{tag}}:
    SUB LR13 LR13 LR15 ; INC LR10 1 ;;
    BGE.S LR13 LR15 input_row_{{tag}} ;;
input_slot_{{tag}}:
    SET LR12 CR0 ;;
    {% for bit in range(7) %}
    {% if (in0_d3 // (2 ** bit)) % 2 %}ADD LR12 LR12 LR13 ;;{% endif %}
    {% if 2 ** (bit + 1) <= in0_d3 %}ADD LR13 LR13 LR13 ;;{% endif %}
    {% endfor %}
    SET LR13 LR11 ; SET LR15 CR0 ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ;;
    INC LR13 1 ; INC LR15 128 ;;
    LD.MULT.CYCLIC LR13 {{cr.weights}} LR15 ;;
    INC LR13 1 ; INC LR15 128 ;;
    LD.MULT.CYCLIC LR13 {{cr.weights}} LR15 ;;
    LD.MULT R0 LR10 {{cr.in0}} ;;
    {% for x in range(kw) %}
    {% set dx = x - padding %}
    {% set lo = [0, (stride-1-dx)//stride]|max %}
    {% set hi = [ow, (in0_d3-1-dx)//stride+1]|min %}
    {% if hi > lo %}
    SET LR15 LR14 ;;
    {{shift('LR15',hi)}}
    {{shift('LR14',lo)}}
    {{shift('LR12',lo*stride+dx)}}
    SET LR13 CR0 ;;
    {% if x %}INC LR13 {{16*x}} ;;{% endif %}
    DEC LR13 128 ;;
packed_dot_{{tag}}_{{x}}:
    {% for d in range(3) %}
    MULT.RC.VE LR13 LR12 0 LR0 {{cr.widths}}.L {{q}} ; AGG.SUM LR14 {{cr.widths}}.L{% if loop.first %} ; INC LR14 1{% endif %} ; INC LR13 128 ;;
    {% endfor %}
    DEC LR13 255 ;;
    DEC LR13 129 ; INC LR12 {{stride}} ; BLT.S LR14 LR15 packed_dot_{{tag}}_{{x}} ;;
    {{shift('LR14',-hi)}}
    {{shift('LR12',-hi*stride-dx)}}
    {% endif %}
    {% endfor %}
    B source_end_{{tag}} ;;
    {% else %}
    SET LR10 LR8 ; SET LR13 LR9 ;;
    {% for bit in range(6) %}
    {% if (pitch // (2 ** bit)) % 2 %}ADD LR10 LR10 LR13 ;;{% endif %}
    {% if 2 ** (bit + 1) <= pitch %}ADD LR13 LR13 LR13 ;;{% endif %}
    {% endfor %}
    {% if padding or (vector and pack > 1) %}{{load_chunk(tag ~ 'prev', -1, 0)}}{% endif %}
    {% for j in range(stride + 1) %}{{load_chunk(tag ~ j, j, 128 * (j + 1))}}{% endfor %}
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
    {% if fast %}
    {# Emit each vertical tap directly instead of rebuilding a loop limit. #}
    SET LR8 LR3 ; SET LR11 LR2 ; SET LR9 LR5 ;;
    INC LR11 3{% if padding %} ; DEC LR9 {{padding}}{% endif %} ;;
    {% for y in range(kh) %}
    {% if y < padding %}BLT.S LR9 CR0 skip_{{tag}}_{{y}} ;;{% endif %}
    BGE.S LR9 {{cr.tail_ds}}.H skip_{{tag}}_{{y}} ;;
    {{source(tag ~ y)}}
skip_{{tag}}_{{y}}:
    INC LR11 {{tap_rows}}{% if not loop.last %} ; INC LR9 1{% endif %} ;;
    {% endfor %}
    {% else %}
    SET LR8 LR3 ; SET LR11 LR2 ;;
    INC LR6 {{n - 1}} ; INC LR11 3 ;;
ci_{{tag}}:
    SET LR9 LR5 ;;
    {% if padding %}DEC LR9 {{padding}} ;;{% endif %}
ky_{{tag}}:
    {% if padding %}BLT.S LR9 CR0 skip_{{tag}} ;;{% endif %}
    BGE.S LR9 {{cr.tail_ds}}.H skip_{{tag}} ;;
    {% if not (vector or fast) %}
    SET LR14 LR6 ;; DEC LR14 {{n}} ;;
    {% endif %}
    {{source(tag)}}
    {% if not (vector or fast) %}
skip_{{tag}}:
    B source_end_{{tag}} ;;
source_end_{{tag}}:
    {% else %}
skip_{{tag}}:
    {% endif %}
    INC LR11 {{tap_rows}} ; INC LR9 1 ; SET LR15 LR5 ;;
    INC LR15 {{kh - padding}} ;;
    BLT.S LR9 LR15 ky_{{tag}} ;;
    {% if cin > groups %}
    ADD LR8 LR8 {{cr.plane}} ; ADD LR15 LR3 {{cr.groupstep}} ;;
    BLT.S LR8 LR15 ci_{{tag}} ;;
    {% endif %}
    INC LR6 1 ;;
    {% endif %}
{% endmacro %}

{% macro store(half) %}
    ACTIVATE.QUANTIZE identity {{half}} {{cr.qf_out0}}.L {{cr.samples}} LR1 ; INC LR1 1 ;;
{% endmacro %}

{# Linear interpolation of the LUT overestimates SiLU near zero.
   Subtract a small triangular correction in the output domain. #}
{% macro curve() %}
    SET LR10 CR0 ; SET LR13 CR1 ; SET LR14 CR0 ;;
    INC LR13 4 ; INC LR14 128 ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.samples}} LR10 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.samples}} LR10 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR14 ; INC LR13 1 ;;
    LD.MULT R0 LR13 {{cr.weights}} ;;
    {% for j in range(2) %}
    MULT.RC.VE LR14 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE relu {{ds}} {{q}} {{cr.samples}} LR10 ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    {% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR14 LR0 0 LR0 {{ds}} {{q}} ; ACC.SUB ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR14 ;;
    MULT.RC.VE LR14 LR0 0 LR0 {{ds}} {{q}} ; ACC.SUB ; DEC LR10 1 ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR14 ;;
    MULT.RC.VE LR14 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
{% endmacro %}

{% macro activate() %}
    {% set oq = cr.qf_out0 ~ '.L' %}
    SET LR15 CR0 ; SET LR13 CR1 ; SET LR10 CR0 ;;
    INC LR15 128 ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.EE LR15 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR13 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% if packed_dw and stride == 2 %}
    {% set samples = 2048 if in0_d3 <= 32 else 256 %}
    SET LR14 CR0 ;;
    {% for i in range((samples-1)//255) %}INC LR14 255 ;;{% endfor %}
    INC LR14 {{(samples-1)%255}} ;;
sample_dw:
    INC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample_dw ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ;;
sum_dw:
    INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; BLT.S LR10 LR14 sum_dw ;;
    {% if correct_curve %}{{curve()}}{% endif %}
    {% elif ip > 1 and not packed_dw %}
    {% set samples = 4096 if in0_d3 <= 7 else 2048 %}
    SET LR14 CR0 ;;
    {% for i in range((samples-3)//255) %}INC LR14 255 ;;{% endfor %}
    INC LR14 {{(samples-3)%255}} ;;
sample_packed:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample_packed ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum_packed:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum_packed ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
    {% else %}
    {% for i in range([sweep_samples - 1, 31] | min) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% endfor %}
    {% if sweep_samples == 128 %}
    {% for block in range(3) %}
    {% for i in range(32) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% endfor %}
    {% endfor %}
    {% endif %}
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    {% for i in range([sweep_samples, 32] | min) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last or sweep_samples == 128 %} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0{% endif %} ;;
    {% endfor %}
    {% if sweep_samples == 128 %}
    {% for block in range(3) %}
    {% for i in range(32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{% if not loop.last or block < 2 %} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endif %}
    {% endif %}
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
    {% if fast %}
    {# Preserve the two activated rows beyond the LUT sweep's scratch. #}
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.samples}} LR7 ; INC LR7 1 ;;
    {% elif partial %}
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
     SET LR3 CR0 ; SET LR15 CR0 ; INC LR2 {{10 if correct_curve else 5}} ;;
    DEC LR1 1 ;;
    {% for i in range(scratch_base // 255) %}INC LR1 255 ;;{% endfor %}
    {% if scratch_base % 255 %}INC LR1 {{scratch_base % 255}} ;;{% endif %}
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    SET LR15 CR1 ; LD.MULT R1 LR15 {{cr.weights}} ; SET LR4 CR0 ;;
group:
    SET LR7 CR0 ; SET LR5 CR0 ;;
row:
    {% if fast %}
     SET LR7 CR0 ;; INC LR7 {{sweep_samples - 1}} ;;
spatial_row:
    {{packed('spatial',ow,1,ds)}}
     SET LR15 CR0 ;; INC LR15 {{sweep_samples + 1}} ;;
    BLT.S LR7 LR15 spatial_row ;;
    {# Keep even columns, packing both rows into one channel-local store. #}
     SET LR10 CR0 ; SET LR14 CR0 ;; INC LR14 {{sweep_samples}} ; LD.MULT.CYCLIC LR14 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_out0}}.L ; ACC.STRIDE 64 on off LR10 ; INC LR14 1 ; LD.MULT.CYCLIC LR14 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_out0}}.L ; ACC.STRIDE 64 on off LR10 ; INC LR10 2 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.samples}} LR1 ;;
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
    SET LR2 LR11 ; BGE.S LR11 {{cr.weight_end}} done ;;
    {# The output channel counter is separate from the bias/clamp index. #}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.limits}}.H group ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ; B group ;;
done:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR4 CR0 ;;
    {% for i in range(scratch_base // 255) %}INC LR8 255 ;;{% endfor %}
    {% if scratch_base % 255 %}INC LR8 {{scratch_base % 255}} ;;{% endif %}
    DEC LR9 1 ;;
repack_channel:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR10 CR0 ;;
repack_pixel:
    LD.MULT R0 LR8 {{cr.samples}} ;;
    MULT.EE LR7 CR1 0 LR0 {{cr.widths}}.L {{cr.qf_out0}}.L ; AGG.SUM.FIRST LR6 {{cr.widths}}.L ;;
    INC LR6 1 ; INC LR7 1 ; INC LR10 1 ;;
    SET LR11 CR0 ;; INC LR11 128 ;;
    BLT.S LR6 LR11 repack_not_full ;;
    INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR9 ; SET LR6 CR0 ;;
repack_not_full:
    BLT.S LR7 LR11 repack_source_not_full ;;
    INC LR8 1 ; SET LR7 CR0 ;;
repack_source_not_full:
    SET LR11 CR0 ;;
    {% for i in range(ow // 255) %}INC LR11 255 ;;{% endfor %}
    {% if ow % 255 %}INC LR11 {{ow % 255}} ;;{% endif %}
    BLT.S LR10 LR11 repack_pixel ;;
    SET LR10 CR0 ; INC LR5 1 ;;
    {% if ow <= 128 %}
    SET LR11 CR0 ;; INC LR11 {{pack * ow}} ;;
    BLT.S LR7 LR11 repack_slot_not_full ;;
    INC LR8 1 ; SET LR7 CR0 ;;
repack_slot_not_full:
    {% else %}
    BEQ LR7 CR0 repack_slot_not_full ;;
    INC LR8 1 ; SET LR7 CR0 ;;
repack_slot_not_full:
    {% endif %}
    SET LR11 CR0 ;;
    {% for i in range(out0_d2 // 255) %}INC LR11 255 ;;{% endfor %}
    {% if out0_d2 % 255 %}INC LR11 {{out0_d2 % 255}} ;;{% endif %}
    BLT.S LR5 LR11 repack_pixel ;;
    {% if ow <= 128 and out0_d2 % pack %}INC LR8 1 ;;{% endif %}
    BEQ LR6 CR0 repack_channel_stored ;;
    INC LR9 1 ; ACTIVATE.QUANTIZE identity {{cr.widths}}.H {{cr.qf_out0}}.L {{cr.out0}} LR9 ;;
repack_channel_stored:
    INC LR4 1 ; SET LR11 CR0 ;;
    {% for i in range(cout // 255) %}INC LR11 255 ;;{% endfor %}
    {% if cout % 255 %}INC LR11 {{cout % 255}} ;;{% endif %}
    BLT.S LR4 LR11 repack_channel ;;
    HALT ;;
