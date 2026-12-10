{% macro move(src, dst, n, chunk) %}
    SET LR7 LR5 ;;
    INC LR7 {{ chunk }} ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    SET LR10 {{ cr.index_lo if n == 8 else 'CR0' }} ; SET LR11 {{ cr.index_hi if n == 8 else cr.index_lo }} ; SET LR12 {{ cr.index_lo if n == 8 else 'CR0' }} ;;
    SET LR13 {{ cr.index_hi if n == 8 else cr.index_lo }} ; ADDBI LRD10 {{ src }} ;;
    ADDBI LRD12 {{ dst }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 {{ 8 - n }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.scalar_last }} scale_loop ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
batch:
    {% for h in range(out0_d1) %}
    SET LR4 CR0 ; SET LR5 LR2 ;;
row_{{ h }}:
    {% for t in range(2) %}
    {% for j in range((out0_d3 + 7) // 8) %}
    {% set x = j * 8 %}
    {% set p = h * out0_d3 + x %}
    {% if x + 8 <= out0_d3 and p % 128 <= 120 %}
    {{ move(p % 128, t * out0_d3 + x, 8, p // 128) }}
    {% else %}
    {{ move(p % 128, t * out0_d3 + x, 4, p // 128) }}
    {% if x + 4 < out0_d3 %}
    {{ move((p + 4) % 128, t * out0_d3 + x + 4, 4, (p + 4) // 128) }}
    {% endif %}
    {% endif %}
    {% endfor %}
    {% if t == 0 %}ADD LR5 LR5 LR6 ;;{% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR5 LR5 LR6 ; INC LR4 1 ;;
    INC LR3 1 ; BLT.S LR4 {{ cr.pair_count }} row_{{ h }} ;;
    {% endfor %}
    ADD LR2 LR2 LR9 ;;
    BLT.S LR2 LR6 batch ;;
    HALT ;;
