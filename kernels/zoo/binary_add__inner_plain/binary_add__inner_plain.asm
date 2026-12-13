    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR10 CR0 ; INC LR12 128 ;;
batch:
    SET LR9 CR0 ; SET LR4 LR11 ;;
row:
    SET LR8 CR0 ; SET LR3 CR0 ;;
pixel:
    SET LR6 LR4 ; SET LR7 CR0 {% if in0_d1 <= 32 %}; SET LR14 CR0{% endif %} ;;
group:
{% if in0_d1 <= 32 %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; DEC LR14 1 ;;
{% for c in range(in0_d1) %}
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.tail_and_one }}.H ; INC LR14 1 {% if not loop.last %}; ADD LR6 LR6 {{ cr.channel_stride }} ; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% else %}
    SET LR14 CR0 ; SET LR13 CR0 ;;
gather_channel:
    LD.MULT R0 LR6 {{ cr.in0 }} ; DEC LR14 1 ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.tail_and_one }}.H ; ADD LR6 LR6 {{ cr.channel_stride }} ; INC LR7 1 ; INC LR14 1 ;;
    INC LR13 1 ; INC LR14 1 ; BEQ LR7 {{ cr.channels }} last_group ;;
    BLT.S LR13 LR12 gather_channel ;;
    LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B group ;;
{% endif %}
last_group:
    LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_and_one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    INC LR8 1 ; INC.MODP2 LR3 CR1 7 ;;
    BNZ LR3 same_chunk ;;
    INC LR4 1 ;;
same_chunk:
    BLT.S LR8 {{ cr.width }} pixel ;;
{% if in0_d3 % 128 != 0 %}
    INC LR4 1 ;;
{% endif %}
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.height }} row ;;
    ADD LR11 LR11 {{ cr.batch_stride }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.batch }} batch ;;
    HALT ;;
