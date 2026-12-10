{% macro pair(count, label) %}
    LD.MULT R0 LR9 {{ cr.w }} ; INC LR9 1 ; SET LR3 CR0 ; SET LR10 LR11 ;;
    LD.MULT R1 LR9 {{ cr.w }} ; INC LR9 1 ; SET LR2 CR0 ; DEC LR3 1 ;;
    INC LR2 127 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
{% if count > 1 %}
    INC LR8 {{ count - 1 }} ;;
{{ label }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR10 LR10 {{ cr.input_stride }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; DEC LR8 1 ; BNE LR8 CR1 {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR10 LR10 {{ cr.input_stride }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; DEC LR5 1 ;;
    SET LR14 {{ cr.batches }} ;;
batch:
    SET LR15 {{ cr.n }} ; SET LR7 CR0 ;;
channel:
    SET LR13 {{ cr.height }} ; SET LR12 LR4 ;;
row:
    SET LR9 LR6 ; SET LR11 LR12 ;;
    DEC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% if k // 128 %}
    SET LR1 {{ cr.full_chunks }} ;;
full_chunk:
    {{ pair(128, 'full_lane') }}
    ADD LR11 LR10 CR0 ;;
    DEC LR1 1 ; BNE LR1 CR1 full_chunk ;;
{% endif %}
{% if k % 128 %}
    {{ pair(k % 128, 'tail_lane') }}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 row ;;
    ADD LR6 LR6 {{ cr.weight_pitch }} ; DEC LR15 1 ; BNE LR15 CR1 channel ;;
    ADD LR4 LR4 {{ cr.height }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
