{# Walk the strided view with the original column/row-base recurrence.
   Keep the contiguous operand in R1 and deposit each sum directly into
   the packed output row, even when it straddles two logical planes. #}
{% set blocks = (in0_d2 + 127) // 128 %}
{% set rem = (in0_d0 * in0_d1) % in0_d2 %}
{% set tail = (out0_d1 * out0_d2) % 128 %}

{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SUB LR4 LR7 CR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    INC LR0 128 ;;
outer:
    SET LR8 LR15 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    SUB LR4 LR7 CR1 ; B plane_check ;;
plane_wrap:
    SUB LR8 LR8 {{ cr.source_depth }} ; INC LR9 {{ blocks }} ;;
plane_check:
    BGE.S LR8 {{ cr.source_depth }} plane_wrap ;;
    SET LR2 LR8 ; SET LR3 LR9 ; SET LR10 CR0 ;;
in1_row:
    SET LR14 {{ cr.limits }}.L ; LD.MULT R1 LR13 {{ cr.in1 }} ;;
source_check:
{% if rem %}
    BLT.S LR2 {{ cr.source_depth }} source_locate ;;
    SUB LR2 LR2 {{ cr.source_depth }} ; INC LR3 {{ blocks }} ;;
source_locate:
{% endif %}
    SET LR5 LR2 ; SET LR6 LR3 ; BLT.S LR2 LR0 source_load ;;
source_reduce:
    DEC LR5 128 ; INC LR6 1 ;;
    BGE.S LR5 LR0 source_reduce ;;
source_load:
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR4 1 ; INC LR14 1 ; INC LR10 1 ;;
    MULT.EE LR5 CR1 0 LR7 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR3 LR3 {{ cr.source_stride }} {% if rem %}; ADD LR2 LR2 LR11{% endif %} ; BEQ LR4 {{ cr.limits }}.L full_store ;;
    MULT.EE LR14 CR1 0 LR7 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; BEQ LR10 {{ cr.plane_limits }}.L plane_end ;;
advance:
    BLT.S LR14 {{ cr.limits }}.H source_check ;;
in1_next:
    INC LR13 1 ; B in1_row ;;
plane_end:
    INC LR13 1 ; INC LR12 1 ; ADD LR8 LR8 {{ cr.source_step }} ;;
    BLT.S LR12 {{ cr.plane_limits }}.H plane_check ;;
{% if tail %}
    {{ store(cr.one ~ '.H') }}
{% endif %}
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.outer_count }} outer ;;
    HALT ;;
full_store:
    MULT.EE LR14 CR1 0 LR7 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    SUB LR4 LR7 CR1 ; INC LR1 1 ; BEQ LR10 {{ cr.plane_limits }}.L plane_end ;;
    B advance ;;
