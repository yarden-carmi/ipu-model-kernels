{% if k == 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 64 ; SET LR8 CR0 ;;
    INC LR8 126 ;;
dot_head:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR6 CR0 ;;
dot_tile:
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
dot_pair:
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR2 ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.astep }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.astep }}.L ; INC LR7 1 ;;
    MULT.RC.VV LR5 R0 0 LR2 {{ cr.astep }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.astep }}.L ; INC LR7 1 ; INC LR1 1 ; BLT.S LR7 LR8 dot_pair ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR6 1 ;;
    INC LR3 1 ; BLT.S LR6 {{ cr.ntiles }} dot_tile ;;
    INC LR0 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.b }} dot_head ;;
    HALT ;;
{% else %}
{# Stream RHS rows while selecting each scalar from the packed A row. #}
{% macro product(first) %}
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC.MODP2 LR10 CR1 7 ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR1 CR0 ;;
    INC LR15 128 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR0 LR15 ;;
    DEC LR0 1 ;;
head:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
row:
    SET LR13 CR0 ;;
tile:
    SET LR9 LR2 ; SET LR10 LR3 ; ADD LR11 LR6 LR13 ;;
    DEC LR10 1 ; SET LR8 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR14 ;;
{% if n == 64 %}
    SET LR12 CR0 ;;
    MULT.RC.VE LR12 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC.MODP2 LR10 CR1 7 ;;
    INC LR12 64 ;;
    DEC LR8 1 ; BEQ LR8 CR1 store ;;
packed_next:
    MULT.RC.VE LR12 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC.MODP2 LR10 CR1 7 ;;
    DEC LR8 1 ; BEQ LR8 CR1 store ;;
    BEQ LR12 CR0 packed_upper ;;
    SET LR12 CR0 ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR14 ; B packed_check ;;
packed_upper:
    INC LR12 64 ;;
packed_check:
    BNE LR10 LR0 packed_next ;;
    INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ; B packed_next ;;
{% else %}
{% if k <= 128 %}
{% if k > 1 %}
    ADD LR11 LR11 {{ cr.ntiles }} ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC.MODP2 LR10 CR1 7 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR14 ;;
{% if k > 2 %}
    SET LR8 CR0 ; SET LR12 {{ cr.k }} ;;
    DEC LR12 3 ;;
fast_next:
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC.MODP2 LR10 CR1 7 ; ADD LR11 LR11 {{ cr.ntiles }} ; INC LR8 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR14 ; BLT.S LR8 LR12 fast_next ;;
{% endif %}
    {{ product(false) }}
{% else %}
    {{ product(true) }}
{% endif %}
    B store ;;
{% else %}
    {{ product(true) }}
    DEC LR8 1 ; BEQ LR8 CR1 store ;;
next:
    ADD LR11 LR11 {{ cr.ntiles }} ;;
    SET LR12 LR15 ;;
    DEC LR12 1 ;;
    BNE LR10 LR12 no_reload ;;
    INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
no_reload:
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR14 ;;
    {{ product(false) }}
    DEC LR8 1 ; BNE LR8 CR1 next ;;
{% endif %}
{% endif %}
store:
{% if n % 128 %}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.ntiles }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; B row_done ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; B tile ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.ntiles }} tile ;;
{% endif %}
row_done:
    INC LR4 1 ;;
    BEQ LR4 {{ cr.m }} end_head ;;
{% if k <= 128 %}
    ADD LR3 LR3 {{ cr.k }} ;;
    BLT.S LR3 {{ cr.astep }} row ;;
    SET LR3 CR0 ; INC LR2 1 ; B row ;;
{% else %}
    ADD LR2 LR2 {{ cr.astep }} ; B row ;;
{% endif %}
end_head:
    ADD LR1 LR1 {{ cr.ahead }} ; ADD LR6 LR6 {{ cr.bhead_new }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.b }} head ;;
    HALT ;;
{% endif %}
