{# Patch view maps (batch,pixel,channel) to NCHW storage at
   channel * H * W + pixel * B + batch. #}
{% set b = out0_d0 %}
{% set p = out0_d1 %}
{% set span = in0_d2 * in0_d3 %}
{% set fast = b == 4 and span == b * p and (p % 32 == 0 or p == 16 or p == 8) and p * out0_d2 % 128 == 0 %}
{% macro store(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
batch:
{% if fast %}
{% set block = [32,p] | min %}
    SET LR6 CR0 ; SET LR2 {{ cr.src_lo }} ; SET LR3 {{ cr.src_hi }} ;;
    ADDB LRD2 LR11 ;;
    SET LR7 LR2 ; SET LR8 LR3 ;;
row:
    SET LR4 {{ cr.dst_lo }} ; SET LR5 {{ cr.dst_hi }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% for i in range(16) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 0 {% if i * 8 % block == 0 %}; SET LR2 LR7 ; SET LR3 LR8{% else %}; ADDBI LRD2 32{% endif %}{% if i %}; ADDBI LRD4 8{% endif %}{% if i == 15 %}; LD.MULT R0 LR1 {{ cr.in1 }}{% endif %} ;;
{% if i != 15 and (i+1)*8 % block == 0 %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% endif %}
{% endfor %}
    {{ store(cr.full) }}
    INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR6 LR14 row ;;
{% else %}
{# General path selects one source lane per word so channel and row
   boundaries need not be aligned to an eight-lane reshape. #}
    SET LR7 CR0 ; SET LR12 CR0 ;;
    SET LR6 LR7 ; SET LR8 CR0 ; SET LR9 LR11 ;;
row:
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
gather:
    SET LR3 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADDB LRD2 LR9 ; INC LR10 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.pixels }} advance_pixel ;;
    INC LR12 1 ; INC LR7 {{ (span + 127) // 128 }} ;;
    BGE.S LR12 {{ cr.channels }} finish_batch ;;
    SET LR6 LR7 ; SET LR9 LR11 ; SET LR8 CR0 ; BEQ CR0 CR0 next_lane ;;
advance_pixel:
    INC LR9 {{ b }} ;;
    BLT.S LR9 LR15 next_lane ;;
    DEC LR9 128 ; INC LR6 1 ;;
next_lane:
    BGE.S LR10 LR15 finish_row ;;
    ADDBI LRD4 1 ; BEQ CR0 CR0 gather ;;
finish_row:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {{ store(cr.full) }}
    INC LR1 1 ; BEQ CR0 CR0 row ;;
finish_batch:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {{ store(cr.tail) }}
    INC LR1 1 ;;
{% endif %}
    INC LR11 1 ;;
    BLT.S LR11 LR13 batch ;;
    HALT ;;
