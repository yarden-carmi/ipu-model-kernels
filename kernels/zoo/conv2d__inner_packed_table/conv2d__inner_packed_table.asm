{% set pitch = (in0_d3 + 127) // 128 %}
{% set ow = out0_d3 %}
{% set paired_wide = 64 < ow <= 128 %}
{% set ip = [1, 128 // in0_d3] | max %}
{% set pack = [2, [1, 128 // ow] | max] | min %}
{% set packed_dw = ip > 1 and cin == groups == cout %}
{% set dense_pair = not packed_dw and in0_d3 in [16, 32] and ow == in0_d3 and kh == 3 and kw == 3 and stride == 1 and padding == 1 and in0_d2 % ip == 0 %}
{% set hs_dw = packed_dw %}
{% set horizontal_dot = packed_dw and stride == 2 and 16 <= in0_d3 <= 32 and ow <= 16 %}
{% set tap_digits = 5 if packed_dw and stride == 2 else 9 %}
{% set bias_digits = 9 if packed_dw else 3 %}
{% set correct_curve = packed_dw and stride == 2 and not hs_dw %}
{% set fast = stride == 2 and ow == 64 and cin == groups == cout and 127 <= in0_d3 <= 130 and kw <= 3 and padding <= 1 and out0_d2 % 2 == 0 %}
{% set vector = ip == 1 and stride == 1 and ow <= 128 and ow % 64 == 0 and kw - padding <= 4 %}
{# Full-width and even-column depthwise rows use eight LUT samples. #}
{% set sweep_samples = 8 if fast or (vector and cin == groups == cout and ow == 128) else 32 %}
{% set wide = stride == 2 and 64 < ow <= 128 and pitch == 2 and kw <= 4 and kw - padding <= 4 %}
{% set direct_pack = wide and ow < 128 and ow % 16 == 0 %}
{% set spatial_wide = direct_pack and out0_d2 % 2 == 0 %}
{# Short horizontal dots use two coefficient rows on the wide stride-two
   path; bias and the other paths retain all three residual digits. #}
{% set digits = 2 if wide else 3 %}
{% set short_vector = vector and ow == 128 and cin == groups == cout %}
{% set direct = short_vector and pitch <= 2 and padding <= 1 and kw <= 3 %}
{% set stream = direct and pitch == 1 and padding == 1 and kh == 3 and kw == 3 %}
{% set vd = 2 if short_vector else 3 %}
{% set tap_rows = ip * ow * tap_digits if horizontal_dot else (9 if hs_dw else 3) if ip > 1 else 3 * kw if fast else vd * kw * pack if vector else 16 * digits %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full_ds ~ '.L' %}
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
{% macro source(tag, xbase=0) %}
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
    {% if horizontal_dot %}
    {# Each coefficient row aligns a whole horizontal dot with the packed
       source row. Sum the taps in one AGG per residual digit. #}
    SET LR12 LR11 ; SET LR15 LR14 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    INC LR15 {{ow}} ;;
    {% for bit in range(7) %}
    {% if (ow * tap_digits // (2 ** bit)) % 2 %}ADD LR12 LR12 LR13 ;;{% endif %}
    {% if 2 ** (bit + 1) <= ow * tap_digits %}ADD LR13 LR13 LR13 ;;{% endif %}
    {% endfor %}
 horizontal_{{tag}}:
    LD.MULT R0 LR12 {{cr.weights}} ;;
    {% for d in range(tap_digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR14 {{ds}} ; INC LR12 1
    {% if loop.first %}; INC LR14 1{% endif %}
    {% if not loop.last %}; LD.MULT R0 LR12 {{cr.weights}}{% else %}; BLT.S LR14 LR15 horizontal_{{tag}}{% endif %} ;;
    {% endfor %}
    B source_end_{{tag}} ;;
    {% else %}
    SET LR12 CR0 ;;
    {% for bit in range(7) %}
    {% if (in0_d3 // (2 ** bit)) % 2 %}ADD LR12 LR12 LR13 ;;{% endif %}
    {% if 2 ** (bit + 1) <= in0_d3 %}ADD LR13 LR13 LR13 ;;{% endif %}
    {% endfor %}
    {% if not hs_dw %}
    SET LR13 LR11 ; SET LR15 CR0 ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ;;
    INC LR13 1 ; INC LR15 128 ;;
    LD.MULT.CYCLIC LR13 {{cr.weights}} LR15 ;;
    INC LR13 1 ; INC LR15 128 ;;
    LD.MULT.CYCLIC LR13 {{cr.weights}} LR15 ;;
    {% endif %}
    LD.MULT R0 LR10 {{cr.in0}} ;;
    {% if hs_dw %}
    SET LR10 LR11 ;;
    {% endif %}
    {% for x in range(kw) %}
    {% set dx = x - padding %}
    {% set lo = [0, (stride-1-dx)//stride]|max %}
    {% set hi = [ow, (in0_d3-1-dx)//stride+1]|min %}
    {% if hi > lo %}
    SET LR15 LR14 ;;
    {{shift('LR15',hi)}}
    {{shift('LR14',lo)}}
    {{shift('LR12',lo*stride+dx)}}
    {% if hs_dw %}
    {# Keep the tap lane fixed across the pixel loop, and the input row
        resident in R0 across the residual digits. #}
    SET LR8 CR0 ; SET LR13 LR11 ; LD.MULT.CYCLIC LR10 {{cr.weights}} LR0 ;;
    DEC LR12 {{stride}} ; DEC LR15 1 ;;
     INC LR13 {{tap_digits}}{% if x %} ; INC LR8 {{16*x}}{% endif %} ; B packed_dot_{{tag}}_{{x}} ;;
dw_next_{{tag}}_{{x}}:
    {{shift('LR14',lo-hi)}}
    {{shift('LR12',(lo-hi)*stride)}}
    LD.MULT.CYCLIC LR10 {{cr.weights}} LR0 ;;
packed_dot_{{tag}}_{{x}}:
    # MULT and AGG read advanced indices; BLT checks the previous destination.
    MULT.RC.VE LR8 LR12 0 LR0 {{cr.widths}}.L {{q}} ; AGG.SUM LR14 {{cr.widths}}.L ; INC LR14 1 ; INC LR12 {{stride}} ; BLT.S LR14 LR15 packed_dot_{{tag}}_{{x}} ;;
    INC LR10 1 ;;
    BLT.S LR10 LR13 dw_next_{{tag}}_{{x}} ;;
    SET LR10 LR11 ; INC LR12 {{stride}} ;;
    {% else %}
packed_dot_{{tag}}_{{x}}:
    SET LR13 CR0 ;;
    {% if x %}INC LR13 {{16*x}} ;;{% endif %}
    {% for d in range(3) %}
    {% if not loop.first %}INC LR13 128 ;;{% endif %}
    MULT.RC.VE LR13 LR12 0 LR0 {{cr.widths}}.L {{q}} ; AGG.SUM LR14 {{cr.widths}}.L{% if loop.first %} ; INC LR14 1{% endif %} ;;
    {% endfor %}
    INC LR12 {{stride}} ; BLT.S LR14 LR15 packed_dot_{{tag}}_{{x}} ;;
    {% endif %}
    {{shift('LR14',-hi)}}
    {{shift('LR12',-hi*stride-dx)}}
    {% endif %}
    {% endfor %}
    {% if hs_dw %}SET LR8 LR3 ; B source_end_{{tag}} ;;
    {% else %}
    B source_end_{{tag}} ;;
    {% endif %}
    {% endif %}
    {% else %}
    SET LR10 LR8 ; SET LR13 LR9 ;;
    {% for bit in range(6) %}
    {% if (pitch // (2 ** bit)) % 2 %}ADD LR10 LR10 LR13 ;;{% endif %}
    {% if 2 ** (bit + 1) <= pitch %}ADD LR13 LR13 LR13 ;;{% endif %}
    {% endfor %}
    {% if padding or (vector and pack > 1) %}{{load_chunk(tag ~ 'prev', -1, 0)}}{% endif %}
    {% for j in range(1 if short_vector and pitch == 1 and kw - padding <= 1 else stride + 1) %}{{load_chunk(tag ~ j, j, 128 * (j + 1))}}{% endfor %}
    SET LR12 CR0 ;; INC LR12 {{128 - padding + xbase * stride}} ;;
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
    {{vector_taps()}}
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

{% macro vector_taps() %}
    {% for x in range(kw) %}
    {% for d in range(vd) %}
    {% set more = x + 1 < kw or d + 1 < vd %}
    {{digit('R0', 'ACC.ADD', (' ; INC LR13 1 ; LD.MULT R0 LR13 ' ~ cr.weights if more else '') ~ (' ; INC LR12 1' if x > 0 and d == 0 else ''))}}
    {% endfor %}
    {% endfor %}
{% endmacro %}

{% macro pixel_row(tag, n, xbase=0) %}
    {% if stream %}
    {# Fixed shift and mask registers let each tap preload the next
       coefficient, including across input rows. #}
    BLT.S LR10 LR3 stream_top_{{tag}} ;;
    {% for y in range(3) %}
    {% if y == 1 %}stream_middle_{{tag}}:{% endif %}
    {% if y == 2 %}BGE.S LR10 LR9 stream_end_{{tag}} ;;{% endif %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR7 ;;
    {% for x in range(kw) %}
    {% for d in range(vd) %}
    {% set last = y == 2 and x == kw - 1 and d == vd - 1 %}
    MULT.RC.VV {{['LR12','LR7','LR11'][x]}} R0 0 {{['LR6','LR0','LR14'][x]}} {{ds}} {{q}} ; ACC.ADD
    {% if x == 0 and d == 0 %}; INC LR10 1{% endif %}
    {% if not last %}; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% else %}; B stream_end_{{tag}}{% endif %}
    ;;
    {% endfor %}
    {% endfor %}
    {% endfor %}
stream_top_{{tag}}:
    INC LR13 {{tap_rows}} ; INC LR10 1 ; LD.MULT R0 LR13 {{cr.weights}} ; B stream_middle_{{tag}} ;;
stream_end_{{tag}}:
    INC LR8 1 ; INC LR5 1 ;;
    {% elif direct %}
    {# Unroll vertical taps and load only the chunks the shifts can reach. #}
    SET LR11 LR2 ; SET LR9 LR5 ; SET LR6 CR0 ;;
    INC LR11 3{% if padding %} ; DEC LR9 {{padding}}{% endif %} ;;
    {% for y in range(kh) %}
    {% if y < padding %}BLT.S LR9 CR0 direct_skip_{{tag}}_{{y}} ;;{% endif %}
    {% if y >= kh - padding or (out0_d2 - 1) + y - padding >= in0_d2 %}
    BGE.S LR9 {{cr.tail_ds}}.H direct_skip_{{tag}}_{{y}} ;;
    {% endif %}
    SET LR12 CR0 ; SET LR13 LR11 ; ADD LR10 LR3 LR9 ;;
    {% if pitch == 2 %}ADD LR10 LR10 LR9 ;;{% endif %}
    {% if padding %}LD.MULT.CYCLIC LR0 {{cr.weights}} LR12 ;;{% endif %}
    INC LR12 128 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR12 ;;
    {% if pitch == 2 or kw - padding > 1 %}
    INC LR12 128{% if pitch == 2 %} ; INC LR10 1{% endif %} ; LD.MULT.CYCLIC {{'LR10 ' ~ cr.in0 if pitch == 2 else 'LR0 ' ~ cr.weights}} LR12 ;;
    DEC LR12 {{128 + padding}} ; LD.MULT R0 LR13 {{cr.weights}} ;;
    {% else %}
    {% if padding %}DEC LR12 {{padding}} ; {% endif %}LD.MULT R0 LR13 {{cr.weights}} ;;
    {% endif %}
    {{vector_taps()}}
direct_skip_{{tag}}_{{y}}:
    INC LR11 {{tap_rows}}{% if not loop.last %} ; INC LR9 1{% endif %} ;;
    {% endfor %}
    {% elif fast %}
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
    INC LR6 {{n - 1}} ; INC LR11 {{bias_digits}} ;;
ci_{{tag}}:
    SET LR9 LR5 ;;
    {% if padding %}DEC LR9 {{padding}} ;;{% endif %}
ky_{{tag}}:
    {% if padding %}BLT.S LR9 CR0 skip_{{tag}} ;;{% endif %}
    BGE.S LR9 {{cr.tail_ds}}.H skip_{{tag}} ;;
    {% if not (vector or fast) %}
    SET LR14 LR6 ;; DEC LR14 {{n}} ;;
    {% endif %}
    {{source(tag,xbase)}}
    {% if not (vector or fast) %}
skip_{{tag}}:
    B source_end_{{tag}} ;;
source_end_{{tag}}:
    {% else %}
skip_{{tag}}:
    {% endif %}
    {% if horizontal_dot %}ADD LR11 LR11 {{cr.widths}}.L{% else %}INC LR11 {{tap_rows}}{% endif %} ; INC LR9 1 ; SET LR15 LR5 ;;
    INC LR15 {{kh - padding}} ;;
    BLT.S LR9 LR15 ky_{{tag}} ;;
    {% if cin > groups %}
    ADD LR8 LR8 {{cr.plane}} ; ADD LR15 LR3 {{cr.groupstep}} ;;
    BLT.S LR8 LR15 ci_{{tag}} ;;
    {% endif %}
    INC LR6 1 ;;
    {% endif %}
{% endmacro %}

{% macro bias() %}
    SET LR13 LR2 {% if stream %}; SET LR10 LR8{% elif not spatial_wide %}; SET LR6 CR0{% endif %} ;;
    LD.MULT R0 LR13 {{cr.weights}} ;;
    {% for d in range(bias_digits) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last or stream %} ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro store(half) %}
    {% if paired_wide and ow < 128 %}
    ACTIVATE.QUANTIZE identity {{half}} {{cr.qf_out0}}.L {{cr.samples}} LR7 ; INC LR7 1 ;;
    {% else %}
    ACTIVATE.QUANTIZE identity {{half}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
{% endmacro %}

{% macro gather(tag, start, count) %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    {% if start %}INC LR12 {{start}} ;;{% endif %}
    {% if count != 128 %}INC LR13 {{(start + count) % 128}} ;;{% endif %}
gather_{{tag}}:
    MULT.EE LR12 CR1 0 LR0 {{cr.widths}}.H {{cr.qf_out0}}.L ; AGG.SUM LR14 {{cr.widths}}.H ; INC LR14 1 ;;
    INC LR12 1 ; BLT.S LR12 LR13 gather_{{tag}} ;;
{% endmacro %}

{% macro pack_wide() %}
    SET LR7 CR0 ;;
    INC LR7 {{sweep_samples - 1}} ;;
wide_spatial:
    {{packed('wide',ow,1,cr.full_ds ~ '.H')}}
    SET LR15 CR0 ;;
    INC LR15 {{sweep_samples + 1}} ;;
    {% if out0_d2 % 2 %}BGE.S LR5 {{cr.limits}}.L wide_join ;;{% endif %}
    BLT.S LR7 LR15 wide_spatial ;;
wide_join:
    SET LR10 CR0 ; SET LR14 CR0 ;;
    DEC LR14 1 ;;
    INC LR10 {{sweep_samples}} ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{cr.samples}} ;;
    {{gather('first',0,ow)}}
    {% if out0_d2 % 2 %}BLT.S LR7 LR15 wide_short ;;{% endif %}
    INC LR10 1 ; LD.MULT R0 LR10 {{cr.samples}} ;;
    {% if ow < 128 %}{{gather('prefix',0,128-ow)}}{% endif %}
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; SET LR14 CR0 ;;
    DEC LR14 1 ;;
    {{gather('suffix',128-ow,2*ow-128)}}
    B wide_last ;;
    {% if out0_d2 % 2 %}
wide_short:
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
    B wide_last ;;
    {% endif %}
wide_last:
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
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
    {% set ds = cr.full_ds ~ '.H' if dense_pair else cr.full_ds ~ '.L' %}
    {% set oq = cr.qf_out0 ~ '.L' %}
    SET LR15 CR0 ; SET LR13 CR1 ; SET LR10 CR0 ;;
    INC LR15 128 ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.EE LR15 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR13 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% if hs_dw or (packed_dw and stride == 2) %}
    {% set samples = 128 if horizontal_dot else 256 if hs_dw else 2048 if in0_d3 <= 32 else 256 %}
    SET LR14 CR0 ;;
    {% for i in range((samples-2)//255) %}INC LR14 255 ;;{% endfor %}
    INC LR14 {{(samples-2)%255}} ;;
sample_dw:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample_dw ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum_dw:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum_dw ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
    {% if correct_curve %}{{curve()}}{% endif %}
    {% elif ip > 1 and not packed_dw %}
    {% set samples = 128 %}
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
    {% for i in range(sweep_samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
    {% endfor %}
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    {% for i in range(sweep_samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0{% endif %} ;;
    {% endfor %}
    {% endif %}
{% endmacro %}

{# Two output rows share a shifted window loaded from adjacent packed rows. #}
{% macro dense_pair_rows() %}
    SET LR7 CR0 ; SET LR9 LR5 ; SET LR15 CR0 ;;
    DEC LR7 1 ; INC LR9 {{ip-1}} ; INC LR15 {{ip}} ;;
pair_div:
    BLT.S LR9 LR15 pair_rem ;;
    SUB LR9 LR9 LR15 ; INC LR7 1 ; B pair_div ;;
pair_rem:
    {% for bit in range(4 if ow == 16 else 5) %}ADD LR9 LR9 LR9 ;;{% endfor %}
    INC LR9 126 ; SET LR8 LR3 ; SET LR11 LR2 ;;
    INC LR11 3 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
pair_ci:
    ADD LR10 LR8 LR7 ; SET LR14 CR0 ; SET LR12 LR9 ;;
    INC LR14 128 ; BLT.S LR7 CR0 pair_top ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR14 ; B pair_next ;;
pair_top:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR14 ;;
pair_next:
    INC LR10 1 ; INC LR14 128 ; BGE.S LR7 {{cr.widths}}.H pair_bottom ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR14 ; B pair_taps ;;
pair_bottom:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR14 ;;
pair_taps:
    SET LR14 CR1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for y in range(3) %}
    {% for d in range(3) %}
    SET LR13 CR0{% if d %} ; DEC LR12 3{% elif y %} ; INC LR12 {{ow-3}}{% endif %} ;;
    {% for x in range(3) %}
    MULT.RC.VE LR12 LR13 0 {{['LR14','LR0','LR6'][x]}} {{cr.widths}}.L {{q}} ; ACC.ADD ; INC LR12 1
    {% if x %} ; INC LR13 16{% endif %}{% if x == 2 %} ; INC LR11 1{% if y < 2 or d < 2 %} ; LD.MULT R0 LR11 {{cr.weights}}{% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endfor %}
    ADD LR8 LR8 {{cr.plane}} ; ADD LR15 LR3 {{cr.groupstep}} ;;
    BLT.S LR8 LR15 pair_ci ;;
    INC LR5 2 ;;
{% endmacro %}

{# Reuse each pair of physical input chunks for every horizontal tap. The
   even lanes are the stride-two outputs; the odd lanes carry no weights. #}
{% macro spatial_chunk() %}
    {{bias()}}
    SET LR8 LR3 ; SET LR11 LR2 ;; INC LR11 3 ;;
wide_ci:
    SET LR9 LR5 ;;
    {% if padding %}DEC LR9 {{padding}} ;;{% endif %}
wide_ky:
    {% if padding %}BLT.S LR9 CR0 wide_skip ;;
    BGE.S LR9 {{cr.tail_ds}}.H wide_skip ;;
    {% endif %}
    ADD LR10 LR9 LR9 ;; ADD LR13 LR8 LR6 ;; ADD LR10 LR10 LR13 ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; SET LR13 CR0 ; BNE LR6 CR0 wide_prev ;;
    INC LR10 1 ; INC LR13 128 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR13 ; B wide_taps ;;
wide_prev:
    {% if padding %}
    DEC LR10 1 ; INC LR13 192 ;; ADD LR13 LR13 LR13 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR13 ;;
    {% endif %}
wide_taps:
    SET LR12 CR0 ; SET LR13 LR11 ; SET LR15 CR0 ;;
    {% if padding == 2 %}SET LR14 CR0 ;;{% endif %}
    {% if padding %}DEC LR12 {{padding}} ; BNE LR6 CR0 wide_unmasked ;;
    INC LR15 {{padding}} ;;
    {% if padding == 2 %}INC LR14 1 ;;{% endif %}
wide_unmasked:
    {% endif %}
    LD.MULT R0 LR13 {{cr.weights}} ;;
    {% for x in range(kw) %}
    {% for d in range(digits) %}
    MULT.RC.VV LR12 R0 0 {{'LR15' if x == 0 and padding else 'LR14' if x < padding else 'LR0'}} {{ds}} {{q}} ; ACC.ADD
    {% if d == 0 and x %}; INC LR12 1{% endif %}
    {% if not (loop.last and x == kw - 1) %}; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
wide_skip:
    INC LR11 {{tap_rows}} ; INC LR9 1 ; SET LR14 LR5 ;;
    {{shift('LR14',kh-padding)}}
    BLT.S LR9 LR14 wide_ky ;;
    ADD LR8 LR8 {{cr.plane}} ; ADD LR14 LR3 {{cr.groupstep}} ;;
    BLT.S LR8 LR14 wide_ci ;;
    {{activate()}}
    INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.samples}} LR7 ;;
{% endmacro %}

{% macro scatter(sample, src, dst, length) %}
    SET LR10 CR0 ; SET LR12 {{cr.widths}} ; SET LR13 {{cr.widths}} ;;
    INC LR10 {{sample}} ; ADDBI LRD12 4 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    SET LR12 {{cr.widths}} ;;
    SET LR14 LR12 ; SET LR15 LR13 ;;
    ADD LR12 LR12 LR12 ; ADD LR13 LR13 LR13 {% if dst %}; ADDBI LRD14 {{dst}}{% endif %} ;;
    {% for i in range(length // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_out0}}.L ; ACC.RESHAPE LRD12 LRD14 0
    {% if loop.first %}{% if src %}; ADDBI LRD12 {{src}}{% endif %}
    {% else %}; ADDBI LRD12 16 ; ADDBI LRD14 8{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro wide_rows() %}
    SET LR7 CR0 ;; INC LR7 {{sweep_samples - 1}} ;;
wide_y:
    SET LR6 CR0 ;;
wide_chunk:
    {{spatial_chunk()}}
    INC LR6 1 ; BLT.S LR6 CR1 wide_chunk ;;
    INC LR5 2 ; SET LR14 CR0 ;; INC LR14 {{sweep_samples + 3}} ;;
    BLT.S LR7 LR14 wide_y ;;
    {{scatter(sweep_samples, 0, 0, 64)}}
    {{scatter(sweep_samples+1, 0, 64, ow-64)}}
    {{scatter(sweep_samples+2, 0, ow, 128-ow)}}
    INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    {{scatter(sweep_samples+2, 2*(128-ow), 0, ow-64)}}
    {{scatter(sweep_samples+3, 0, ow-64, ow-64)}}
    INC LR1 1 ; ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
{% endmacro %}

{% macro packed(tag,n,count,half,partial=false) %}
    {{bias()}}
    {% if dense_pair %}
    {{dense_pair_rows()}}
    {% else %}
slot_{{tag}}:
    {{pixel_row(tag,n)}}
    {% if ow <= 128 and not stream %}INC LR5 {{stride}} ;;{% endif %}
    {% if partial %}BGE.S LR5 {{cr.limits}}.L finish_{{tag}} ;;{% endif %}
    {% if count > 1 %}
    SET LR15 CR0 ;; INC LR15 {{n * count}} ;;
    BLT.S LR6 LR15 slot_{{tag}} ;;
    {% endif %}
finish_{{tag}}:
    {% endif %}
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
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    SET LR15 CR1 ; LD.MULT R1 LR15 {{cr.weights}} ; SET LR4 CR0 ;;
group:
    SET LR7 CR0 ; SET LR5 CR0 ;;
    {% if stream %}
    SET LR8 LR3 ; SET LR12 CR0 ; ADD LR9 LR3 {{cr.plane}} ;;
    SET LR11 CR0 ; SET LR6 CR1 ; SET LR14 CR0 ;;
    INC LR12 127 ; INC LR7 128 ; INC LR11 129 ;;
    DEC LR8 1 ; DEC LR14 1 ;;
    {% endif %}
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
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_out0}}.L ; ACC.STRIDE 64 on off LR10 ; INC LR10 2 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    {% elif spatial_wide %}
    {{wide_rows()}}
    {% elif direct_pack %}
    {{bias()}}
    {{pixel_row('pair_head',ow)}}
    INC LR5 {{stride}} ;;
    {% if out0_d2 % 2 %}BGE.S LR5 {{cr.limits}}.L pair_odd ;;{% endif %}
    {{pixel_row('pair_prefix',128-ow)}}
    {{activate()}}
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    {{bias()}}
    {{pixel_row('pair_tail',2*ow-128,128-ow)}}
    {{activate()}}
    ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    INC LR5 {{stride}} ;;
    {% if out0_d2 % 2 %}
    B pair_complete ;;
pair_odd:
    {{activate()}}
    ACTIVATE.QUANTIZE identity {{cr.full_ds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
pair_complete:
    {% endif %}
    {% elif paired_wide and ow < 128 and not stream %}
    {{pack_wide()}}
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
    {% if ow == 128 and out0_d2 % 2 %}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% if stream %}INC LR2 {{3 + kh * tap_rows}} ;;
    BGE.S LR2 {{cr.weight_end}} done ;;
    {% else %}SET LR2 LR11 ; BGE.S LR11 {{cr.weight_end}} done ;;{% endif %}
    {# The output channel counter is separate from the bias/clamp index. #}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.limits}}.H group ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ; B group ;;
done:
    HALT ;;
