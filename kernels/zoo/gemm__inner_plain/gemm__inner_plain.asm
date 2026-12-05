    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR15 {{ cr.m }} ; DEC LR6 1 ;;
row:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    DEC LR9 1 ; DEC LR10 1 ;;
tile:
{% if bias %}
{% for i in range(2) %}
    LD.MULT R0 LR10 {{ cr.b }} ; INC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i == 0 %}.FIRST{% endif %} ;;
{% endfor %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    SET LR11 LR5 ; SET LR12 {{ cr.chunks }} ;;
    DEC LR11 1 ;;
chunk:
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 1 ; SET LR13 CR0 ;;
    INC LR13 2 ;;
plane:
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR4 CR0 ;;
    INC LR4 125 ;;
tap:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ; INC LR3 1 ; BLT.S LR3 LR4 tap ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; DEC LR13 1 ;;
    BNE LR13 CR0 plane ;;
    DEC LR12 1 ;;
    BNE LR12 CR0 chunk ;;
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    ADD LR5 LR5 {{ cr.chunks }} ; DEC LR15 1 ;;
    BNE LR15 CR0 row ;;
    HALT ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; B tile ;;
