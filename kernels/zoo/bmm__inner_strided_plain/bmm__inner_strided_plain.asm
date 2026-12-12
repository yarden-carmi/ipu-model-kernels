{# RHS rows span output columns. Stream them one ahead, with the
   query in R0 and the output tile staying in the accumulator. #}
{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro stream() -%}
    ADD LR10 LR10 {{ cr.tiles }} ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; INC LR11 1
{%- endmacro %}
{% macro tile(j, ds, last) %}
    SET LR10 LR9 ; SET LR11 LR2 ;;
    SET LR12 LR11 ; DEC LR11 1 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} ; {{ stream() }} ; INC LR12 {{ s0_k - 3 }} ;;
reduce_{{ j }}:
    {{ mac() }} ; {{ stream() }} ; BLT.S LR11 LR12 reduce_{{ j }} ;;
    {{ mac() }} ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.dot }} ; INC LR9 1 ;;
    MULT.VE LR15 {{ cr.scale }} 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    {% if s0_k > 128 and not last %}
    LD.MULT R1 LR13 {{ cr.in0 }} ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; DEC LR5 1 ;;
group:
    SET LR4 {{ cr.rows_heads }}.H ;;
head:
    SET LR7 LR1 ; SET LR14 {{ cr.rows_heads }}.L ;;
row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR3 ;;
{% if s0_k > 128 %}
    SET LR13 LR7 ;;
    INC LR13 1 ; LD.MULT R1 LR13 {{ cr.in0 }} ;;
{% endif %}
{% for j in range((out0_d3 + 127) // 128) %}
    {{ tile(j, tail if loop.last else full, loop.last) }}
{% endfor %}
    ADD LR7 LR7 {{ cr.astride }} ; DEC LR14 1 ;;
    BNE LR14 CR0 row ;;
    ADD LR3 LR3 {{ cr.headstep }}{% if s0_k >= 128 %} ; INC LR1 {{ s0_k // 128 }}{% endif %}{% if s0_k % 128 %} ; INC LR2 64{% endif %} ;;
{% if s0_k % 128 %}
    BLT.S LR2 LR15 advance_head ;;
    SET LR2 CR0 ; INC LR1 1 ;;
advance_head:
{% endif %}
    DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR1 LR1 {{ cr.groupfix }} ; SET LR2 CR0 ; DEC LR6 1 ; BNE LR6 CR1 group ;;
    HALT ;;
