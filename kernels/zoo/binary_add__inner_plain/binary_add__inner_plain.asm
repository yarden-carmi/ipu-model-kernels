{% macro chunk(n, label, mask) %}
    SET LR1 LR12 ; SET LR3 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR3 1 ;;
{% if n > 1 %}
{{ label }}_loop:
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ; ADD LR1 LR1 {{ cr.input_step }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR14 {{ label }}_loop ;;
{% endif %}
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ; LD.MULT R0 LR4 {{ cr.operand }} ; SET LR14 LR4 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ;  # Batch index.
    ;;
batch:
    SET LR11 LR5 ; SET LR2 CR0 ; SET LR6 CR0 ;;
row:
    SET LR9 LR11 ; SET LR13 CR0 ;;
channel:
    SET LR12 LR9 {% if (in0_d2 - 1) // 128 > 32 %}; SET LR7 CR0{% endif %} ;;
{% if in0_d2 > 128 %}
{% if (in0_d2 - 1) // 128 <= 32 %}
{% for i in range((in0_d2 - 1) // 128) %}
    SET LR14 CR0 ;;
    INC LR14 125 ;;
    {{ chunk(128, 'full_' ~ i, 'CR15.L') }}
    ADD LR12 LR1 {{ cr.input_step }} ;;
{% endfor %}
{% else %}
full_chunk:
    SET LR14 CR0 ;;
    INC LR14 125 ;;
    {{ chunk(128, 'full', 'CR15.L') }}
    ADD LR12 LR1 {{ cr.input_step }} ; INC LR7 1 ; BLT.S LR7 LR10 full_chunk ;;
{% endif %}
{% endif %}
    SET LR14 CR0 ;;
    INC LR14 {{ (in0_d2 - 1) % 128 - 2 }} ;;
    {{ chunk((in0_d2 - 1) % 128 + 1, 'tail', cr.partial_tail ~ '.L') }}
    ADD LR9 LR9 {{ cr.plane_step }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.channels_count }} channel ;;
    INC LR6 1 ; INC LR2 1 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
    BNE LR2 LR7 same_chunk ;;
    INC LR11 1 ; SET LR2 CR0 ;;
same_chunk:
    BLT.S LR6 {{ cr.height }} row ;;
    ADD LR5 LR5 {{ cr.batch_stride }} ; INC LR8 1 ; BLT.S LR8 LR15 batch ;;
    HALT ;;
