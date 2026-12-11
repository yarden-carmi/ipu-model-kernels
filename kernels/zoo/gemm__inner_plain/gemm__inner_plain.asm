{% set ds = cr.full ~ '.L' %}
    SET LR10 CR0 ; SET LR14 CR0 ; SET LR9 {{ cr.rows }} ;;
row:
    SET LR7 CR0 ; SET LR11 CR0 ; SET LR15 {{ cr.channels }} ;;
channel:
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR4 LR14 ; SET LR5 LR11 ; SET LR6 CR0 ;;
    SET LR12 CR0 ;;
{% for i in range((s0_k - 1) // 255) %}    INC LR12 255 ;;{% endfor %}
{% if (s0_k - 1) % 255 %}    INC LR12 {{ (s0_k - 1) % 255 }} ;;{% endif %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    SET LR8 CR0 ;; INC LR8 128 ;;
dot:
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR6 1 ;;
    BLT.S LR6 LR8 no_wrap ;;
    SET LR6 CR0 ; INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
no_wrap:
    BLT.S CR0 LR12 dot ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ;;
    SET LR11 LR5 ; LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.c }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR15 1 ;;
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR7 1 ; B channel ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR14 {{ (s0_k + 127) // 128 }} ;;
    DEC LR9 1 ; BLT.S CR0 LR9 row ;;
    HALT ;;
