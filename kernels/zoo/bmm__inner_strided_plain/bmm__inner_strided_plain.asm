{# Each RHS row holds 128 keys at one feature. Stream one feature
   ahead while broadcasting the current query's corresponding scalar. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro sweep(tag, half, target) %}
{{ tag }}:
    SUB LR6 LR1 {{ cr.strides }}.L ; SET LR7 {{ cr.heads_rows }}.H ; SUB LR9 LR12 {{ cr.strides }}.H ;;
{{ tag }}_row:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SUB LR8 LR4 {{ cr.strides }}.H ; SUB LR10 LR2 CR1 ; ADD LR6 LR6 {{ cr.strides }}.L ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 {{ cr.strides }}.H ;;
    {{ mac(true) }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 {{ cr.strides }}.H ; INC LR10 1 ; BEQ LR10 LR11 {{ tag }}_last ;;
{{ tag }}_reduce:
    {{ mac() }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 {{ cr.strides }}.H ; INC LR10 1 ; BLT.S LR10 LR11 {{ tag }}_reduce ;;
{{ tag }}_last:
    {{ mac() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; ADD LR9 LR9 {{ cr.strides }}.H ; INC LR10 1 ; DEC LR7 1 ; BNE LR7 CR0 {{ tag }}_row ;;
    B {{ target }} ;;
{% endmacro %}

    SET LR3 {{ cr.heads_rows }}.L ; INC LR15 128 ;;
head:
    ADD LR11 LR2 {{ cr.k }} ; SET LR4 LR13 ; SET LR5 {{ cr.strides }}.H ;;
    DEC LR11 2 ; SET LR12 LR14 ;;
tile:
    BEQ LR5 CR1 tail ;;
    {{ sweep('full', 'L', 'next_tile') }}
next_tile:
    INC LR4 1 ; INC LR12 1 ; DEC LR5 1 ; B tile ;;
    {{ sweep('tail', 'H', 'next_head') }}
next_head:
    DEC LR3 1 ; ADD LR2 LR2 {{ cr.k }} ; ADD LR13 LR13 {{ cr.headstep }} ; BEQ LR3 CR0 done ;;
    ADD LR14 LR9 CR1 ; BLT.S LR2 LR15 head ;;
    SET LR2 CR0 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
