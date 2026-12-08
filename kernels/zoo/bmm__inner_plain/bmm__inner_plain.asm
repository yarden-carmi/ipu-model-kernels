{# Stream B vectors while broadcasting successive packed A values. #}
{% macro product(first=false) %}
    MULT.RC.VE LR13 LR11 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{% endmacro %}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ; SET LR13 CR0 ; DEC LR3 1 ;;
batch:
    SET LR6 CR0 ;;
row:
    SET LR9 LR8 ; SET LR10 {{ cr.k }} ; SET LR11 CR0 ;;
    DEC LR11 1 ; SET LR12 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ;;
    BEQ LR10 CR1 single ;;
    {{ product(true) }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; INC LR11 1 ; INC LR9 1 ; DEC LR10 1 ;;
    INC LR12 1 ;;
reduce:
    BLT.S LR12 {{ cr.full }} next ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR7 1 ; DEC LR11 1 ;;
next:
    BEQ LR10 CR1 last ;;
    {{ product() }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; INC LR11 1 ; INC LR9 1 ; DEC LR10 1 ;;
    INC LR12 1 ; B reduce ;;
single:
    {{ product(true) }} ; INC LR11 1 ; B store ;;
last:
    {{ product() }} ; INC LR11 1 ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.m }} row ;;
    ADD LR8 LR8 {{ cr.k }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.b }} batch ;;
    HALT ;;
