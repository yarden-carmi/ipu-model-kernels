    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
group:
    SET LR4 {{ cr.mh }}.H ; SET LR5 {{ cr.mh }}.L ; SET LR12 {{ cr.kpack }}.H ;;
head:
    SET LR6 {{ cr.n }} ;;
column:
    SET LR7 CR0 ;;
tile:
    ADD LR8 LR0 LR7 ; ADD LR9 LR1 LR12 ; SET LR10 {{ cr.kpack }}.L ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3{% if k > 32 %} ; ADD LR9 LR9 {{ cr.bstride }}{% endif %} ;;
{% if k <= 32 %}
{% for i in range(k) %}
    MULT.RC.VE LR3 LR5 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if loop.first else '' }}{% if not loop.last %} ; ADD LR8 LR8 {{ cr.ahead }} ; ADD LR9 LR9 {{ cr.bstride }}{% endif %} ;;
{% if not loop.last %}
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3 ;;
{% endif %}
{% endfor %}
{% else %}
    MULT.RC.VE LR3 LR5 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR8 LR8 {{ cr.ahead }} ; DEC LR10 2 ;;
    BEQ LR10 CR0 last ;;
inner:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3 ; ADD LR9 LR9 {{ cr.bstride }} ;;
    MULT.RC.VE LR3 LR5 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR8 LR8 {{ cr.ahead }} ; DEC LR10 1 ; BNE LR10 CR1 inner ;;
last:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR5 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
store:
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR5 1 ; DEC LR6 1 ;;
    BLT.S LR5 LR13 column_check ;;
    SET LR5 CR0 ; INC LR12 1 ;;
column_check:
    BNE LR6 CR0 column ;;
    ADD LR0 LR0 LR15 ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR0 LR0 LR11 ; ADD LR1 LR1 {{ cr.group_rows }} ; DEC LR14 1 ; BNE LR14 CR1 group ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
