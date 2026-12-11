{% macro product() -%}
MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L
{%- endmacro %}
{% macro store(ds) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
{% macro segment(src, dst, length, final) %}
    {% for i in range(0, length, 8) %}
        {% set n = [8, length-i] | min %}
        {% if i == 0 %}
    SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ; SET LR12 {{ cr.indices_lo }} ;;
    SET LR13 {{ cr.indices_hi }} ; ADDBI LRD10 {{ src+i+n-8 }} ;;
    ADDBI LRD12 {{ dst+i+n-8 }} {% if i == 0 %}; LD.MULT R0 LR14 {{ cr.in0 }} {% endif %} ;;
        {% endif %}
    {{ product() }} ; ACC.RESHAPE LRD10 LRD12 {{ 8-n }}
        {% if i > 0 %}; ADDBI LRD10 {{ n }} ; ADDBI LRD12 {{ n }}{% endif %}
        {% if i == 0 and not final %}; INC LR14 1{% endif %}
        {% if final and i+n == length %}; {{ store(cr.ds_tail) }}{% endif %} ;;
    {% endfor %}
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
    BEQ LR4 {{ cr.out0_d3 }} scale_ready ;;
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d3 }} scale_loop ;;
scale_ready:
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
{% if out0_d3 <= 128 and out0_d1 <= 16 and out0_d1 * (16 + (out0_d3+7)//8) <= 420 %}
    {# Fixed head boundaries, runtime sequence and batch loops. #}
batch:
    {% for h in range(out0_d1) %}
        {% set start = (h*out0_d3) % 128 %}
        {% set first = [128-start, out0_d3] | min %}
    SET LR5 LR2 ; SET LR4 CR0 ;;
    {% if h*out0_d3//128 %}INC LR5 {{ h*out0_d3//128 }} ;;{% endif %}
head_{{ h }}:
    SET LR14 LR5 ;;
        {% if start == 0 %}
    LD.MULT R0 LR14 {{ cr.in0 }} ;;
    {{ product() }} ; ACC.ADD.FIRST ; {{ store(cr.ds_tail) }} ;;
        {% else %}
    {{ segment(start, 0, first, first == out0_d3) }}
    {% if first < out0_d3 %}{{ segment(0, first, out0_d3-first, true) }}{% endif %}
        {% endif %}
    INC LR4 1 ; ADD LR5 LR5 {{ cr.inputstride }} ;;
    INC LR3 1 ; BLT.S LR4 {{ cr.out0_d2 }} head_{{ h }} ;;
    {% endfor %}
    ADD LR2 LR2 LR7 ;;
    BLT.S LR2 LR8 batch ;;
{% else %}
    {# General stream: walk a sequence's input columns continuously across heads. #}
    SET LR5 CR0 ;;
sequence:
    SET LR14 LR2 ; SET LR3 LR1 ; SET LR4 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR14 {{ cr.in0 }} ;;
head:
    SET LR15 {{ cr.out0_d3 }} ;;
chunk:
    SET LR12 CR0 ; SET LR13 CR0 ;;
lane:
    {{ product() }} ; ACC.RESHAPE LRD10 LRD12 7 ;;
    ADDBI LRD10 1 ; ADDBI LRD12 1 ; DEC LR15 1 ;;
    BLT.S LR11 CR0 next_input ;;
check_output:
    BEQ LR15 CR0 tail ;;
    BLT.S CR0 LR13 lane ;;
    {{ store(cr.ds_full) }} ;;
    INC LR3 1 ; B chunk ;;
next_input:
    INC LR14 1 ; SET LR10 CR0 ; SET LR11 CR0 ; BEQ LR15 CR0 tail ;;
    LD.MULT R0 LR14 {{ cr.in0 }} ; B check_output ;;
tail:
    {{ store(cr.ds_tail) }} ;;
    INC LR3 1 ; BNE LR4 CR0 next_head ;;
    SET LR1 LR3 ;;
next_head:
    INC LR4 1 ;;
    BEQ LR4 LR6 next_sequence ;;
    ADD LR3 LR3 LR9 ; LD.MULT R0 LR14 {{ cr.in0 }} ; B head ;;
next_sequence:
    ADD LR2 LR2 {{ cr.inputstride }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d2 }} sequence ;;
    SET LR1 LR3 ; SET LR5 CR0 ; BLT.S LR2 LR8 sequence ;;
{% endif %}
    HALT ;;
