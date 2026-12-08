{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.vector_mask ~ '.L' %}
{% macro mac(scalar, first=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{{ '.FIRST' if first else '' }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
out_y:
    SET LR3 CR0 ;;
{% if padding %}    DEC LR3 {{ padding }} ;;{% endif %}
out_x:
    SET LR5 CR0 ; SET LR10 CR0 ;;
out_block:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR4 LR2 ; SET LR11 CR0 ;;
    {{ mac('CR1', true) }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {{ mac('CR1') }} ; INC LR5 1 ;;
ky:
    BLT.S LR4 CR0 skip_y ;;
    BGE.S LR4 {{ cr.input_hw }}.H skip_y ;;
    SET LR8 LR4 ; SET LR14 CR0 ;;
{% if in0_d2 > 128 %}
    BLT.S LR8 LR15 first_chunk ;;
    DEC LR8 128 ; INC LR14 1 ;;
first_chunk:
{% endif %}
    SET LR6 LR3 ; SET LR12 CR0 ;;
kx:
    BLT.S LR6 CR0 skip_x ;;
    BGE.S LR6 {{ cr.input_hw }}.L skip_x ;;
    ADD LR7 LR6 LR14 ; SET LR9 CR0 ;;
{% if in0_d2 > 128 %}    ADD LR7 LR7 LR6 ;;{% endif %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    BGE.S LR9 {{ cr.channels }} ic_last ;;
ic:
    {{ mac('LR8') }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {{ mac('LR8') }} ; ADD LR7 LR7 {{ cr.plane }} ; LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR9 1 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; BLT.S LR9 {{ cr.channels }} ic ;;
ic_last:
    {{ mac('LR8') }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {{ mac('LR8') }} ; INC LR5 1 ; B end_x ;;
skip_x:
    ADD LR5 LR5 {{ cr.skip }}.L ;;
end_x:
    INC LR6 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.filter }}.L kx ;;
    B end_y ;;
skip_y:
    ADD LR5 LR5 {{ cr.skip }}.H ;;
end_y:
    INC LR4 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.filter }}.H ky ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.blocks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B next_pixel ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B out_block ;;
next_pixel:
    INC LR3 {{ stride }} ;;
    BLT.S LR3 {{ cr.ends }}.L out_x ;;
    INC LR2 {{ stride }} ;;
    BLT.S LR2 {{ cr.ends }}.H out_y ;;
    HALT ;;
