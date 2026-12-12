{# The recorded query view is contiguous in head-major order. Each
   RHS row holds a token tile for one feature. #}
{% macro mac(first=false, next=true) -%}
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR12 1
    {% if next %} ; ADD LR11 LR11 {{ cr.tiles }} ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 {% endif %}
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5
{%- endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.s0_b }} ;;
    SET LR7 {{ cr.out0_d1 }} ; DEC LR5 1 ;;
head:
    SET LR9 {{ cr.s0_m }} ;;
row:
    SET LR10 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
tile:
    ADD LR11 LR4 LR10 ; SET LR12 LR2 ; SET LR14 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; SET LR1 LR8 ; DEC LR12 1 ;;
    {{ mac(true) }} ; B lanes ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    ADD LR11 LR11 {{ cr.tiles }} ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
    {{ mac() }} ;;
lanes:
{% for i in range(31) %}
    {{ mac() }} ;;
{% endfor %}
{% for i in range(31) %}
    {{ mac() }} ;;
{% endfor %}
    {{ mac(next=false) }} ; DEC LR14 1 ; BEQ LR14 CR1 store_tile ;;
    INC.MODP2 LR12 CR1 7 ;;
    DEC LR12 1 ; BNE LR12 CR0 chunk ;;
    INC LR1 1 ; B chunk ;;
store_tile:
    BEQ LR10 {{ cr.last_tile }} tail ;;
    {{ store('L') }} ; INC LR5 1 ; INC LR10 1 ; BEQ {{ cr.blocks }} CR1 tile ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; B tile ;;
tail:
    {{ store('H') }} ; INC LR5 1 ; DEC LR9 1 ; INC.MODP2 LR12 CR1 7 ;;
    SET LR8 LR1 ; SET LR2 LR12 ; BNE LR12 CR0 row_check ;;
    INC LR8 1 ;;
row_check:
    BNE LR9 CR0 row ;;
    DEC LR6 1 ; BEQ LR6 CR1 done ;;
    SUB LR4 LR11 LR10 ; DEC LR7 1 ;;
    ADD LR4 LR4 {{ cr.tiles }} ; BEQ LR7 CR0 batch ;;
    B head ;;
batch:
    ADD LR8 LR8 LR13 ; ADD LR4 LR4 LR15 ; SET LR2 CR0 ;;
    SET LR7 {{ cr.out0_d1 }} ; B head ;;
done:
    HALT ;;
