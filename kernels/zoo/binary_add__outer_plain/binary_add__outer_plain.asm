{# Gather one transposed row directly into the accumulator. The load
   replaces R0 after MULT has consumed the current feature row. #}
{% macro add_chunk(label, size, limit, mask) %}
    SET LR5 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    DEC LR5 1 ;;
{% if size > 1 %}
{{ label }}:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.single }}.L ; INC LR5 1 ; ADD LR7 LR7 {{ cr.blocks }} ; LD.MULT R0 LR7 {{ cr.in0 }} ; BLT.S LR5 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.single }}.L ; INC LR5 1 ; ADD LR7 LR7 {{ cr.blocks }} ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; INC LR4 1 ;;
{% endmacro %}

    INC LR12 128 ; INC LR10 125 ; DEC LR9 1 ;;
batch:
    SET LR14 CR0 ; SET LR6 CR0 ; SET LR4 LR1 ;;
row:
    SET LR7 LR11 ; SET LR8 {{ cr.width }} ;;
{% if in0_d2 >= 128 %}
chunk:
    {{ add_chunk('gather_full', 128, 'LR10', 'CR15.L') }}
    DEC LR8 128 ;;
    BGE.S LR8 LR12 chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ add_chunk('gather_tail', in0_d2 % 128, 'LR13', cr.tail ~ '.L') }}
{% endif %}
    INC LR14 1 ; INC LR6 1 ; ADD LR4 LR4 LR2 ;;
    BLT.S LR14 {{ cr.rows }} check_wrap ;;
    INC LR15 1 ; ADD LR11 LR11 {{ cr.batch_stride }} ; ADD LR1 LR1 LR3 ;;
    BLT.S LR15 {{ cr.batches }} batch ;;
    HALT ;;
check_wrap:
    BLT.S LR6 LR12 row ;;
    SET LR6 CR0 ; INC LR11 1 ; B row ;;
