{% macro load_weight() -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR10 {{ cr.rows }} ; SET LR11 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR3 LR11 ;;
    SET LR7 {{ cr.k }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ;;
{% if k % in0_d3 == 0 and in0_d3 <= 32 %}
{% macro mac(i) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 {% if i == in0_d3 - 1 %}; SUB LR7 LR7 LR13{% endif %} ;;
{% endmacro %}
{% for i in range(in0_d3) %}{{ mac(i) }}{% endfor %}
    INC LR2 1 ; SET LR3 CR0 ; BNE LR7 CR0 chunk ;;
{% else %}
lane:
{% if k % in0_d3 == 0 and in0_d3 % 2 == 0 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 {% if k % in0_d3 == 0 %}; BNE LR3 LR15 lane{% else %}; DEC LR7 1 ; BEQ LR3 LR15 advance{% endif %} ;;
{% if k % in0_d3 != 0 %}
    BNE LR7 CR0 lane ;;
    INC LR3 1 ; B finish ;;
advance:
{% endif %}
    INC LR2 1 ; SET LR3 CR0 {% if k % in0_d3 == 0 %}; SUB LR7 LR7 LR13{% endif %} ;;
    BNE LR7 CR0 chunk ;;
{% endif %}
finish:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR5 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.residual }} LR5 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    SET LR8 LR2 ; SET LR11 LR3 ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;

{# Transpose the residual first; then transpose the high part and add it. #}
{% macro store_transposed(ds, passid) %}
{% if passid == 1 %}
    SET LR9 LR5 ;;
    INC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.out0 }} ;;
    MULT.VE LR13 CR1 0 LR13 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') if passid == 1 else 'identity' }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
{% macro transpose(passid) %}
    SET LR10 {{ cr.rows }} ; SET LR11 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ; SET LR13 CR0 ;;
batch{{ passid }}:
    SET LR7 {{ cr.n }} ; SET LR8 CR0 ; SET LR15 LR12 ;;
    SET LR0 CR0 ; SET LR1 CR0 ;;
column{{ passid }}:
    ADD LR4 LR11 LR8 ; SET LR6 LR14 ;;
block{{ passid }}:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR9 LR12 ;;
    DEC LR9 1 ;;
    LD.MULT R0 LR4 {{ cr.residual if passid == 0 else cr.tmp }} ;;
gather{{ passid }}:
    MULT.VE LR13 CR1 0 LR13 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR4 {{ cr.residual if passid == 0 else cr.tmp }} ; ADD LR4 LR4 {{ cr.tiles }} ; DEC LR6 1 ; BEQ LR6 CR1 block_tail{{ passid }} ;;
    ADDBI LRD2 1 ; DEC LR9 1 ; BNE LR9 CR0 gather{{ passid }} ;;
    {{ store_transposed(cr.full, passid) }}
    B block{{ passid }} ;;
block_tail{{ passid }}:
    {{ store_transposed(cr.mtail, passid) }}
    ADDBI LRD0 1 ; DEC LR15 1 ; DEC LR7 1 ; BEQ LR7 CR1 next_batch{{ passid }} ;;
    BNE LR15 CR0 column{{ passid }} ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 LR12 ;;
    INC LR8 1 ; B column{{ passid }} ;;
next_batch{{ passid }}:
    SUB LR11 LR4 LR8 ; SUB LR10 LR10 LR14 ; BNE LR10 LR14 batch{{ passid }} ;;
{% endmacro %}
{{ transpose(0) }}
{{ transpose(1) }}
    HALT ;;
