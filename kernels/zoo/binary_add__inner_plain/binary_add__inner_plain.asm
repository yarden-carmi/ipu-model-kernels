{% macro gather(count, mask, label) %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if count > 1 %}
    INC LR5 {{ count - 2 }} ;;
{{ label }}:
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.masks }}.H ; ADD LR2 LR2 {{ cr.stride }} ; INC LR4 1 ; DEC LR5 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S CR0 LR5 {{ label }} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.masks }}.H ; ADD LR2 LR2 {{ cr.stride }} ; INC LR4 1 ;;
    LD.MULT R1 LR1 {{ cr.operand }} ; SET LR14 LR1 ;;
    MULT.VE LR13 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
batch:
    SET LR7 CR0 ; SET LR3 CR0 ; SET LR10 LR9 ;;
column:
    SET LR6 CR0 ; SET LR11 LR10 ;;
channel:
    SET LR2 LR11 ; SET LR12 CR0 ;;
{% if in0_d2 > 128 %}
chunk:
    INC LR12 1 ;;
    BEQ LR12 {{ cr.chunks }} last_chunk ;;
    {{ gather(128, 'CR15.L', 'full_gather') }}
    BEQ CR0 CR0 chunk ;;
last_chunk:
{% endif %}
    {{ gather((in0_d2 - 1) % 128 + 1, cr.masks ~ '.L', 'tail_gather') }}
    ADD LR11 LR11 {{ cr.plane }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channels }} channel ;;
    INC LR7 1 ; INC LR3 1 ;;
    BLT.S LR7 {{ cr.width }} more_columns ;;
    ADD LR9 LR9 LR15 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.batches }} batch ;;
    HALT ;;
more_columns:
    {% if in0_d3 > 128 %}
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR3 LR14 column ;;
    SET LR3 CR0 ; INC LR10 1 ;;
    {% endif %}
    BEQ CR0 CR0 column ;;
