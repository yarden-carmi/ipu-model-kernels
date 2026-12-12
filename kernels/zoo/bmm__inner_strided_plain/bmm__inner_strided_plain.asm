{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set qs = cr.scratch_fmt ~ '.L' %}
{% set qe = cr.scratch_fmt ~ '.H' %}
{% set tiles = (s0_n+127)//128 %}
{% macro lut(base) %}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR5 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro dot_tile(i, ds) %}
    SUB LR5 LR7 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 LR14 ; INC LR5 1 ;;
dot_{{ i }}:
    {{ mac(false) }} ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 LR14 ; INC LR5 1 ; BLT.S LR5 LR13 dot_{{ i }} ;;
    {{ mac(false) }} ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.work }} LR12 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR14 {{ cr.tile_info }}.L ;;
head:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR12 CR0 ; SET LR13 LR7 ;;
    INC LR13 {{ s0_k-3 }} ; SET LR3 LR10 ;;
{% for i in range(tiles) %}
{% if not loop.first %}
    INC LR12 1 ;;
    ADD LR3 LR10 LR12 ;;
{% endif %}
    {{ dot_tile(i, tail if loop.last else full) }}
{% endfor %}

    # Compute the global row max, keeping only the active lanes of the tail.
    SET LR4 CR0 ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
{% for i in range(tiles) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qs }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ cr.tile_info }}.H {{ qs }} {{ cr.work }} LR14{% else %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.work }}{% endif %} ;;
{% endfor %}
    {{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR14 {{ cr.work }} ; SET LR4 CR0 ;;
{% for i in range(tiles) %}
{% set ds = tail if loop.last else full %}
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ ds }} {{ qs }} ; ACC.ADD.FIRST ;;
    MULT.EE LR15 {{ cr.gain }} 0 LR0 {{ ds }} {{ qs }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ qe }} {{ cr.work }} LR4 ;;
    INC LR4 1 ;;
{% endfor %}

    {{ lut(cr.lut_reciprocal) }}
    SET LR4 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
{% for i in range(tiles) %}
{% set ds = tail if loop.last else full %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qe }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE reciprocal {{ cr.tile_info }}.H {{ qe }} {{ cr.work }} LR14{% else %}; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.work }} LR0{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR14 {{ cr.work }} ; SET LR4 CR0 ;;
{% for i in range(tiles) %}
{% set ds = tail if loop.last else full %}
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ ds }} {{ qe }} ; ACC.ADD.FIRST ;;
    # Remove the minimum-scale residue of an all-underflowed exponential tile.
    MULT.EE LR15 {{ cr.floor_fix }} 0 LR0 {{ ds }} {{ qe }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; INC LR4 1 ;;
{% endfor %}
    ADD LR10 LR10 {{ cr.rhs_head }} ; INC LR7 {{ s0_k }} ; DEC LR8 1 ; BEQ LR8 CR1 done ;;
    BLT.S LR7 LR15 head ;;
    SET LR7 CR0 ; INC LR9 1 ; B head ;;
done:
    HALT ;;
