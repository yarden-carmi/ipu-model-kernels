{# The view visits flat (stored) offsets b + B*y + B*H*x.
   LR13:LR10 holds the row base and column at x=0; LR2:LR3 walks x.
   Gather directly into the packed output accumulator, with in1 resident
   in R0 for its entire source row and the selected in0 row in R1. #}
{% macro store(mask) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}
{% macro add() %}
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.lane_masks }}.L ; ADD LR3 LR3 {{ cr.steps }}.L ; ADD LR2 LR2 {{ cr.step_rows }} ; INC LR4 1 ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR5 {{ cr.lane_masks }}.L ;;
{% endmacro %}
    INC LR15 128 ;;
    DEC LR7 1 ;;
batch:
    SET LR10 LR9 ; SET LR13 CR0 ; SET LR6 CR0 ;;
normalize_y:
    BLT.S LR10 {{ cr.widths }}.L start_y ;;
    SUB LR10 LR10 {{ cr.widths }}.L ; ADD LR13 LR13 {{ cr.steps }}.H ; B normalize_y ;;
start_y:
    SET LR2 LR13 ; SET LR3 LR10 ; SET LR4 CR0 ;;
in1_chunk:
    LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR7 1 ; SET LR8 CR0 ;;
gather:
{% if (out0_d0 * out0_d1) % in0_d2 != 0 %}
    BLT.S LR3 {{ cr.widths }}.L locate ;;
    SUB LR3 LR3 {{ cr.widths }}.L ; ADD LR2 LR2 {{ cr.steps }}.H ;;
{% endif %}
locate:
    SET LR11 LR2 ; SET LR12 LR3 ;;
{% set chunk_steps = (in0_d2 - 1) // 128 %}
{% if chunk_steps <= 32 %}
{% for i in range(chunk_steps) %}
    BLT.S LR12 LR15 load ;;
    SUB LR12 LR12 LR15 ; INC LR11 1 ;;
{% endfor %}
{% else %}
locate_chunk:
    BLT.S LR12 LR15 load ;;
    SUB LR12 LR12 LR15 ; INC LR11 1 ; B locate_chunk ;;
{% endif %}
load:
    LD.MULT R1 LR11 {{ cr.in0 }} ; ADD LR12 LR12 LR15 ;;
    {{ add() }}
    INC LR5 1 ; INC LR8 1 ;;
    BLT.S LR5 LR15 next_x ;;
    {{ store('CR15.L') }} ; SET LR5 CR0 ;;
    INC LR1 1 ;;
next_x:
    BGE.S LR4 {{ cr.widths }}.H end_y ;;
    BLT.S LR8 LR15 gather ;;
    B in1_chunk ;;
end_y:
    INC LR6 1 ; ADD LR10 LR10 {{ cr.batches }} ;;
    BLT.S LR6 {{ cr.height }} normalize_y ;;
{% if (out0_d1 * out0_d2) % 128 != 0 %}
    {{ store(cr.lane_masks ~ '.H') }} ; SET LR5 CR0 ;;
    INC LR1 1 ;;
{% endif %}
{% if ((out0_d1 + 255) // 256) * 2 * out0_d2 > (out0_d1 * out0_d2 + 127) // 128 %}
    SET LR11 LR14 ;;
pad:
    {{ store(cr.empty ~ '.L') }} ; DEC LR11 1 ;;
    INC LR1 1 ; BNE LR11 CR0 pad ;;
{% endif %}
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.batches }} batch ;;
    HALT ;;
