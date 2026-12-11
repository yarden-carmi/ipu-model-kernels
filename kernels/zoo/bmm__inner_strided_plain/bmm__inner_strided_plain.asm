{# Pack query heads, then calculate four output rows in each accumulator row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
head_pack:
    SET LR4 CR0 ;;
pack_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dot }}.L {{ cr.qf_in0 }}.L {{ cr.query }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ;;
    ADD LR2 LR2 {{ cr.k }} ;;
    BLT.S LR2 LR10 pack_next ;;
    DEC LR2 128 ; INC LR1 1 ;;
pack_next:
    BLT.S LR4 {{ cr.m }} pack_row ;;
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.b }} head_pack ;;
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    DEC LR4 1 ; DEC LR9 1 ;;
head:
    SET LR5 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.query }} ; SET LR6 CR0 ; SET LR7 LR3 ;;
{% if n <= 64 and n % 2 == 0 %}
{% for i in range(n // 2) %}
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.L ; INC LR9 1 ; INC LR7 1 ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.L ; INC LR9 1 ;;
{% endfor %}
{% else %}
col:
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.L ; INC LR9 1 ; INC LR6 1 ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.L ; INC LR9 1 ; INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 {{ cr.n }} col ;;
{% endif %}
    INC LR1 1 ; INC LR5 1 ;;
    INC LR12 1 ;;
    BLT.S LR12 LR13 next_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; SET LR12 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
next_row:
    BLT.S LR5 {{ cr.m }} row ;;
    ADD LR3 LR3 {{ cr.rhsrows }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.b }} head ;;
    HALT ;;
