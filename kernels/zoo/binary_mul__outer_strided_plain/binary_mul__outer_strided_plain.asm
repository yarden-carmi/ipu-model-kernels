    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR9 CR0 ;;
    INC LR2 128 ; SET LR6 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; SET LR10 LR9 ;;
{% for b in range(in0_d0) %}
{% for g in range((in0_d1 + 127) // 128) %}
{% if g %}
    INC LR10 {{ g }} ;;
{% endif %}
{% if b %}
    ADD LR10 LR10 {{ cr.batch_stride }} ;;
{% endif %}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; SET LR10 LR9 ;;
{% endfor %}
{% endfor %}
    INC LR9 {{ (in0_d1 + 127) // 128 }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.blocks }} channel ;;
    HALT ;;
