{% set planes = ((in0_d2 + 8) // 9) * ((9 * in0_d3 + 127) // 128) %}
{% macro mask(p) -%}
{%- set chunks = (9 * in0_d3 + 127) // 128 -%}
{%- set last_chunks = (((in0_d2 - 1) % 9 + 1) * in0_d3 + 127) // 128 -%}
{{ (cr.empty if p // chunks == (in0_d2 - 1) // 9 and p % chunks >= last_chunks else (cr.plane_tail if p // chunks == (in0_d2 - 1) // 9 and p % chunks == last_chunks - 1 else (cr.group_end if p % chunks == chunks - 1 else cr.full))) }}
{%- endmacro %}
{% macro block(b, count) %}
    SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR1 {{ b }} ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
block_{{ b }}:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; INC LR0 1 ;;
{% for p in range(planes) %}
    MULT.RC.VE LR4 LR3 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask(p) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if p + 1 < planes %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; INC LR0 1 {% else %}; INC LR3 1 ; BLT.S LR3 {{ count }} block_{{ b }} {% endif %};;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 {{ cr.slot }} ;;
    DEC LR0 1 ; DEC LR2 1 ;;
{% for b in range((in0_d1 + 127) // 128) %}
{{ block(b, cr.block_tail if b == (in0_d1 + 127) // 128 - 1 else cr.block_full) }}
{% endfor %}
    HALT ;;
