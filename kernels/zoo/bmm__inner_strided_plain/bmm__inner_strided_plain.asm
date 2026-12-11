{% macro mac(first=false) %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
{% macro load_b() %}LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.temp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.temp }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    {{ bump('ADD') }} ;;
    {{ bump('SUB') }} ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
{% macro bump(acc) %}
    MULT.VE LR13 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L ; ACC.{{ acc }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ; DEC LR4 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.temp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.temp }} ;;
    {# A small normal bump to flush scratch round-trip denormals. #}
    {% for i in range(24) %}
    {{ bump('ADD.FIRST') }} ;;
    {{ bump('ADD') }} ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.temp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.temp }} ;;
    {% endfor %}
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; ADD LR14 LR2 {{ cr.s0_k }} ;;
    SET LR15 LR2 ; SET LR12 LR14 ; LD.MULT R0 LR11 {{ cr.in0 }} ; BLT.S LR14 LR13 first ;;
    SET LR12 LR13 ;;
first:
    {{ load_b() }} ;;
    DEC LR12 2 ; DEC LR15 1 ;;
    BEQ LR15 LR12 single ;;
    {{ mac(true) }} {{ load_b() }} ADD LR9 LR9 {{ cr.steps }}.H ; INC LR15 1 ; B reduce_check ;;
single:
    {{ mac(true) }} ADD LR9 LR9 {{ cr.steps }}.H ; INC LR15 1 ; B segment_done ;;
reduce:
    {{ mac() }} {{ load_b() }} ADD LR9 LR9 {{ cr.steps }}.H ; INC LR15 1 ;;
reduce_check:
    BLT.S LR15 LR12 reduce ;;
    {{ mac() }} ADD LR9 LR9 {{ cr.steps }}.H ; INC LR15 1 ;;
segment_done:
    INC LR12 2 ;;
    BEQ LR12 LR14 store_tile ;;
    SUB LR14 LR14 LR13 ; INC LR11 1 ; SET LR15 CR0 ;;
    SET LR12 LR14 ; LD.MULT R0 LR11 {{ cr.in0 }} ; BLT.S LR14 LR13 preload ;;
    SET LR12 LR13 ;;
preload:
    {{ load_b() }} DEC LR12 2 ; DEC LR15 1 ; B reduce_check ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.steps }}.H full ;;
    {{ store('H') }}
    INC LR8 1 ; ADD LR7 LR7 {{ cr.steps }}.L ;;
    BLT.S LR8 {{ cr.counts }}.L row ;;
    DEC LR6 1 ; INC LR5 1 ; ADD LR2 LR2 {{ cr.s0_k }} ;;
    BEQ LR6 CR0 done ;;
    SUB LR3 LR9 LR10 ;;
    INC LR3 1 ;;
normalize:
    BLT.S LR2 LR13 normalized ;;
    SUB LR2 LR2 LR13 ; INC LR1 1 ; B normalize ;;
normalized:
    BLT.S LR5 {{ cr.counts }}.H head ;;
    ADD LR1 LR1 {{ cr.agap }} ; ADD LR3 LR3 {{ cr.bgap }} ; SET LR5 CR0 ;;
    SET LR2 CR0 ; B head ;;
full:
    {{ store('L') }}
    B tile ;;
done:
    HALT ;;
