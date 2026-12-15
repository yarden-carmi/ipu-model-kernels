{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(30, -1, -1) %}
{% if value >= 2 ** bit %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // (2 ** bit)) % 2 %}
    INC {{ reg }} 1 ;;
{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR15 {{ cr.batches }} ;;
batch:
    SET LR13 CR0 ; SET LR8 {{ cr.n }} ;;
channel:
    SET LR11 LR10 ;;
    {{ number('LR9', in0_d2) }}
height:
    SET LR12 CR0 ;;
    {{ number('LR7', (in0_d3 + 127) // 128) }}
tile:
    ADD LR2 LR11 LR12 ; SET LR4 LR13 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
{% for chunk in range((k + 127) // 128) %}
    LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 CR0 ;;
    INC LR4 1 ; LD.MULT R1 LR4 {{ cr.w }} ; SET LR6 CR0 ;;
    INC LR6 127 ; INC LR4 1 ; DEC LR3 1 ;;
    {{ number('LR14', [128, k - chunk * 128] | min) }}
mac_{{ chunk }}:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; ADD LR2 LR2 {{ cr.row_step }} ; DEC LR14 1 ; BNE LR14 CR1 mac_{{ chunk }} ;;
{% endfor %}
    DEC LR7 1 ; BEQ LR7 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR12 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    {{ number('LR6', in0_d1 * ((in0_d3 + 255) // 256) * 2) }}
    ADD LR11 LR11 LR6 ; DEC LR9 1 ; BNE LR9 CR1 height ;;
    ADD LR13 LR13 {{ cr.weight_stride }} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    ADD LR10 LR10 {{ cr.batch_stride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
