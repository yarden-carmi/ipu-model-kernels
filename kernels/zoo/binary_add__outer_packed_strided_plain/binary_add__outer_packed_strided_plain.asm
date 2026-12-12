{# Walk the transposed view in column order. Its flat storage index is
   column * height + row, so consecutive output lanes consume consecutive
   storage indices. A source row group contains two storage columns. #}
{% macro gather(slot, block, lane, next) %}
    ADD LR10 LR2 {{ block }} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE {{ lane }} CR1 0 LR0 {{ cr.full }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.H ; INC LR3 1 ; DEC LR13 1 ; SET LR14 {{ next }} ;;
    BGE.S LR3 {{ cr.source_width }}.L wrap_source ;;
    {% if slot %}ADD LR2 LR2 {{ cr.source_width }}.H ;;{% endif %}
    B gathered ;;
{% endmacro %}

{% macro store(ds) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR10 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; SET LR11 CR0 ;;
{% endmacro %}

    INC LR15 127 ; INC LR14 1 ;;
batch:
    SET LR2 LR9 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 {{ cr.odd_start }}.L ;;
    SET LR8 {{ cr.odd_start }}.H ; SET LR14 CR0 ;;
pair:
    SET LR13 {{ cr.pair_size }} ;;
{% if out0_d2 % 2 %}
    BLT.S LR4 {{ cr.last_pair }}.L element ;;
    SET LR13 {{ cr.last_pair }}.H ;;
{% endif %}
element:
    BNZ LR14 odd ;;
    {{ gather(false, 'LR5', 'LR6', 'LR15') }}
odd:
    {{ gather(true, 'LR7', 'LR8', 'CR0') }}
wrap_source:
    SET LR3 CR0 ; SET LR2 LR9 ; SET LR14 CR0 ;;
    INC LR6 1 ; INC LR8 1 ;;
    BLE.S LR6 LR15 even_ok ;;
    SET LR6 CR0 ; INC LR5 1 ;;
even_ok:
    BLE.S LR8 LR15 gathered ;;
    SET LR8 CR0 ; INC LR7 1 ;;
gathered:
    BGE.S LR11 LR15 full_row ;;
    INC LR11 1 ; BNZ LR13 element ;;
{% if out0_d2 % 2 %}
    BLT.S LR4 {{ cr.last_pair }}.L pair_tail ;;
    {{ store(cr.tail ~ '.H') }}
    B end_pair ;;
pair_tail:
{% endif %}
    {{ store(cr.tail ~ '.L') }}
    B end_pair ;;
full_row:
    {{ store(cr.full ~ '.L') }}
    BNZ LR13 element ;;
end_pair:
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.pairs }}.L pair ;;
    ADD LR9 LR9 {{ cr.batch }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.pairs }}.H batch ;;
    HALT ;;
