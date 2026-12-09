    SET LR0 CR0 ; SET LR1 LR14 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
group:
    SET LR4 {{ cr.mh }}.H ;;
head:
    SET LR5 LR1 ; SET LR6 {{ cr.n }} ;;
column:
{% if k <= 32 and m <= 128 %}
    SET LR8 LR0 ; SET LR11 CR0 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    DEC LR11 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3 ;;
{% for i in range(k) %}
    MULT.RC.VE LR3 LR11 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if i == 0 else '' }} ; INC LR11 1{% if not loop.last %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR5 LR5 LR13 ; DEC LR6 1 ;;
    INC LR2 1 ; BNE LR6 CR0 column ;;
    ADD LR0 LR0 {{ cr.ahead }} ; ADD LR1 LR1 {{ cr.head_stride }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR1 LR1 LR15 ;;
    BNE LR1 {{ cr.all_group_rows }} group ;;
    HALT ;;
{% else %}
    SET LR7 CR0 ;;
tile:
    ADD LR8 LR0 LR7 ; SET LR9 LR5 ; SET LR10 {{ cr.k }} ;;
    SET LR11 CR0 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3 ;;
{% if k <= 32 %}
    DEC LR11 1 ;;
{% for i in range(k) %}
    MULT.RC.VE LR3 LR11 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if i == 0 else '' }} ; INC LR11 1{% if not loop.last %} ; ADD LR8 LR8 {{ cr.tiles }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3{% endif %} ;;
{% endfor %}
{% else %}
    MULT.RC.VE LR3 LR11 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.tiles }} ; DEC LR10 1 ;;
    BEQ LR10 CR0 store ;;
inner:
    INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 loaded ;;
    INC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
loaded:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR11 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.tiles }} ; DEC LR10 1 ; BNE LR10 CR1 inner ;;
{% endif %}
store:
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; ADD LR5 LR5 LR13 ; DEC LR6 1 ; BNE LR6 CR1 column ;;
    ADD LR0 LR0 {{ cr.ahead }} ; ADD LR1 LR1 {{ cr.head_stride }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR1 LR1 LR15 ;;
    BNE LR1 {{ cr.all_group_rows }} group ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
{% endif %}
