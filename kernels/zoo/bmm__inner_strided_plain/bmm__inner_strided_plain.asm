{# A query's reduction axis is contiguous. Hold it in R0 and stream keys
   one load ahead through the cyclic register. The final prefetch is still
   in bounds: this heads view reads the middle third of the key storage. #}
{% macro mac(first=false, repeat=false) -%}
    MULT.RC.VE LR15 LR11 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ; ADD LR9 LR9 {{ cr.stride }}.H ; INC LR11 1 ; DEC LR8 1 ; {% if repeat %}BNE LR8 CR1 reduce{% else %}BEQ LR8 CR1 store{% endif %} ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR3 {{ cr.b }} ;;
    SUB LR2 LR15 CR1 ;;
group:
    SET LR4 {{ cr.heads_lanes }}.L ; SET LR7 LR0 ;;
head:
    SET LR5 LR7 ; SET LR6 {{ cr.k_m }}.H ;;
row:
    SET LR12 CR0 ; {% if in0_d3 <= 128 %}LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
tile:
    ADD LR9 LR1 LR12 ; SET LR8 {{ cr.k_m }}.L ; SUB LR11 LR15 CR1 ;;
    {% if in0_d3 > 128 %} SET LR10 LR5 ; LD.MULT R0 LR10 {{ cr.in0 }} ;; {% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ;;
    {{ mac(true) }}
{% if in0_d3 <= 128 %}
reduce:
    {{ mac(repeat=true) }}
{% else %}
    {% for i in range(15) %}{{ mac() }}{% endfor %}
block:
    {% for i in range(16) %}{{ mac() }}{% endfor %}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.heads_lanes }}.H next_block ;;
    INC LR10 1 ; SUB LR11 LR15 CR1 ; LD.MULT R0 LR10 {{ cr.in0 }} ; B block ;;
next_block:
    DEC LR11 1 ; B block ;;
{% endif %}
store:
    INC LR12 1 ;;
    BEQ LR12 {{ cr.tile_chunks }}.L tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR5 LR5 {{ cr.stride }}.L ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    SUB LR1 LR9 LR12 ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    INC LR1 1 ; ADD LR7 LR7 {{ cr.tile_chunks }}.H ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR1 LR1 LR14 ; ADD LR0 LR0 LR13 ; B group ;;
done:
    HALT ;;
