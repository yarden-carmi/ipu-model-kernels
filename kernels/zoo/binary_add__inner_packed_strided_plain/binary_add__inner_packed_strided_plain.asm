{% set A = out0_d0 %}
{% set B = out0_d1 %}
{% set C = out0_d2 %}
{% set S = A * B %}
{% set V = (B + 127) // 128 %}
{% set P = C // 16 %}
{% set period = 128 // S if S < 128 else 1 %}
// Eight b coordinates for one a, by sixteen c coordinates. Both inputs
// are gathered into the same tile order before the vector add.
{% macro gather(is_a) %}
{% set ptr = 'LR10' if is_a else 'LR14' %}
{% set base = cr.in0 if is_a else cr.in1 %}
{% set fmt = cr.qf_in0 if is_a else cr.qf_in1 %}
    SET LR2 {{ cr.tile }} ; SET LR3 {{ cr.tile }} ; LD.MULT R0 {{ ptr }} {{ base }} ;;
    ADDBI LRD2 64 ;;
    SET LR2 {{ cr.tile }} ;;
    {% if is_a %}
    SET LR4 {{ cr.src }} ; SET LR5 {{ cr.src }} ;;
    ADDBI LRD4 {{ 4*A }} ;;
    SET LR4 {{ cr.src }} ;;
    ADDB LRD4 LR7 ;;
    {% else %}
    SET LR4 {{ cr.src_b_plain }} ; SET LR5 {{ cr.src_b_plain }} ;;
    ADDBI LRD4 4 ;;
    SET LR4 {{ cr.src_b_plain }} ;;
    ADDB LRD4 LR9 ;;
    {% endif %}
    {% for j in range(16) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ fmt }}.L ; ACC.RESHAPE LRD4 LRD2 0 ;
    {% if j %}ADDBI LRD2 1 ;{% endif %}
    {% if is_a and j and S < 128 %}ADDBI LRD4 {{ S if j % period else S - 128 }} ;{% endif %}
    {% set step = (S // 128 if S >= 128 else (1 if (j + 1) % period == 0 else 0)) if is_a else V %}
    {% if step %}INC {{ ptr }} {{ step }} ;{% endif %}
    {% if j < 15 %}LD.MULT R0 {{ ptr }} {{ base }} ;
    {% else %}ACTIVATE.QUANTIZE identity CR15.L {{ fmt }}.L {{ cr.tiles }} {{ 'LR13' if is_a else 'LR11' }} ;{% endif %} ;;
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;;
batch:
    SET LR6 CR0 ; SET LR7 LR1 ; SET LR9 CR0 ;;
    SET LR15 CR0 ;;
group:
    SET LR10 LR6 ; SET LR14 LR8 ; SET LR11 CR0 ;;
    INC LR11 16 ;;
    // The two sets of panels occupy disjoint scratch rows.
    SET LR13 CR0 ;;
panel:
    {{ gather(true) }}
    {{ gather(false) }}
    SET LR2 {{ cr.qf_in0 }} ;;
    BEQ LR2 {{ cr.qf_in1 }} next_panel ; LD.MULT R0 LR13 {{ cr.tiles }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.tiles }} LR13 ;;
next_panel:
    INC LR11 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.tail }}.H panel ;;

    SET LR14 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR11 112 ; INC LR13 32 ;;
{% macro unpack(first, chunk, fmt) %}
    SET LR10 CR0 ;;
    {% if not first or chunk %}INC LR10 {{ 16 * (not first) + 8 * chunk }} ;;{% endif %}
    LD.MULT R0 LR10 {{ cr.tiles }} ;;
    SET LR2 {{ cr.src_b_plain }} ; SET LR3 {{ cr.src_b_plain }} ;;
    ADDBI LRD2 4 ;;
    SET LR2 {{ cr.src_b_plain }} ;;
    SET LR4 {{ cr.src_b_plain }} ; SET LR5 {{ cr.src_b_plain }} ;;
    ADDBI LRD4 4 ;;
    SET LR4 {{ cr.src_b_plain }} ;;
    ADDB LRD4 LR14 ;;
    {% set count = [8, P - 8 * chunk] | min %}
    {% for p in range(count) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ fmt }}.L ; ACC.RESHAPE LRD4 LRD2 0 ;
    {% if p %}ADDBI LRD2 8 ; ADDBI LRD4 -8 ;{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ fmt }}.L ; ACC.RESHAPE LRD4 LRD2 0 ;
    ADDBI LRD2 8 ; ADDBI LRD4 8 ;
    {% if not loop.last %}INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tiles }} ;{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR2 {{ cr.qf_in0 }} ;;
    BNE LR2 {{ cr.qf_in1 }} emit_sum ;;
emit_row:
    {% for chunk in range((P + 7) // 8) %}
    {% set mask = cr.tail ~ '.L' if loop.last else 'CR15.L' %}
    {{ unpack(true, chunk, cr.qf_in0) }}
    ACTIVATE.QUANTIZE identity {{ mask }} {{ cr.qf_in0 }}.L {{ cr.tiles }} LR13 ;;
    {{ unpack(false, chunk, cr.qf_in1) }}
    LD.MULT R0 LR13 {{ cr.tiles }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    INC LR12 1 ; {% if loop.last %}INC LR14 16 ; BLT.S LR14 LR11 emit_row ;{% endif %} ;;
    {% endfor %}
    B next_group ;;
emit_sum:
    {% for chunk in range((P + 7) // 8) %}
    {% set mask = cr.tail ~ '.L' if loop.last else 'CR15.L' %}
    {{ unpack(true, chunk, cr.qf_out0) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    INC LR12 1 ; {% if loop.last %}INC LR14 16 ; BLT.S LR14 LR11 emit_sum ;{% endif %} ;;
    {% endfor %}
next_group:

    INC LR7 {{ 8 * A }} ; INC LR9 8 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    BLT.S LR7 LR10 a_lane_ok ;;
    DEC LR7 128 ; INC LR6 1 ;;
a_lane_ok:
    BLT.S LR9 LR10 b_lane_ok ;;
    DEC LR9 128 ; INC LR8 1 ;;
b_lane_ok:
    INC LR15 8 ;;
    BLT.S LR15 {{ cr.dims }}.L group ;;
    ADD LR8 LR8 {{ cr.batch_step }} ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.dims }}.H batch ;;
    HALT ;;
