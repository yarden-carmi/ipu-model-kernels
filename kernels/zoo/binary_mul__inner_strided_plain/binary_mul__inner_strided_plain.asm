{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_full ~ '.L' %}
{% macro product(slot='LR0') -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }}
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
{% macro lut(table) %}
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    {# Synthesize the broadcast 1/sqrt(head width) coefficient. #}
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
    {% if out0_d3 > 1 %}
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD
    ; INC LR4 1 ; BLT.S LR4 LR12 scale_loop ;;
    {% endif %}
    {{ lut(cr.lut_rsqrt) }}
    ACTIVATE.QUANTIZE rsqrt {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;

{# Process one stored token at a time, scattering complete output rows to
   their head planes. The last byte of each reshape operand names a lane. #}
{% if out0_d3 <= 128 and out0_d1 <= 8 %}
    SET LR5 LR2 ; SET LR6 LR3 ;;
batch:
    SET LR1 {{ cr.out0_d2 }} ;;
token:
    SET LR2 LR8 ; SET LR3 LR9 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    {% for h in range(out0_d1) %}
        {% set first = h * out0_d3 %}
        {% set left = [out0_d3, 128 - first % 128] | min %}
        {% for p in range(2) %}
            {% set n = left if p == 0 else out0_d3 - left %}
            {% if n %}
                {% set src = first % 128 if p == 0 else 0 %}
                {% set dst = 0 if p == 0 else left %}
                {% if p or (h and first % 128 == 0) %}
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
                {% endif %}
    SET LR14 LR5 ; SET LR15 LR6 ; SET LR12 LR5 ;;
    SET LR13 LR6 ;;
                {% for g in range((n + 7) // 8) %}
                    {% set k = [8, n - 8 * g] | min %}
                    {% set s = (src if g == 0 else 8) + k - 8 %}
                    {% set d = (dst if g == 0 else 8) + k - 8 %}
    {{ product() }} ; ACC.RESHAPE LRD14 LRD12 {{ 8 - k }}
                    {% if s %}; ADDBI LRD14 {{ s }}{% endif %}
                    {% if d %}; ADDBI LRD12 {{ d }}{% endif %}
                    {% if g * 8 + k == n and dst + n == out0_d3 %}; {{ store(cr.ds_tail) }}{% endif %} ;;
                {% endfor %}
            {% endif %}
        {% endfor %}
        {% if not loop.last %}
    ADD LR3 LR3 {{ cr.out0_d2 }} ;;
        {% endif %}
    {% endfor %}
    ADD LR8 LR8 {{ cr.input_chunks }} ; INC LR9 1 ; DEC LR1 1 ;;
    BNZ LR1 token ;;
    ADD LR9 LR9 LR10 ; BLT.S LR8 {{ cr.batch_end }} batch ;;
{% else %}
{% macro gather(tag, ds, last) %}
    SET LR13 CR0 ;;
{{ tag }}:
    {{ product() }} ; ACC.RESHAPE LRD14 LRD12 7 ; BEQ LR13 {{ last }} {{ tag }}_store ;;
    ADDBI LRD14 1 ; ADDBI LRD12 1 ;;
    BLT.S LR15 CR0 {{ tag }}_next_source ;;
    B {{ tag }} ;;
{{ tag }}_next_source:
    INC LR2 1 ; SET LR15 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; B {{ tag }} ;;
{{ tag }}_store:
    {{ store(ds) }} ; ADDBI LRD14 1 ;;
    INC LR3 1 ;;
    BGE.S LR15 CR0 {{ tag }}_done ;;
    INC LR2 1 ; SET LR15 CR0 ;;
{{ tag }}_done:
{% endmacro %}
    SET LR12 CR0 ; SET LR14 CR0 ;;
batch:
    SET LR1 {{ cr.out0_d2 }} ;;
token:
    SET LR2 LR8 ; SET LR3 LR9 ; SET LR15 CR0 ;;
    SET LR11 {{ cr.out0_d1 }} ;;
head:
    {% if out0_d3 > 128 %}
    SET LR4 LR6 ;;
full_chunk:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {{ gather('gather_full', cr.ds_full, 'CR11') }}
    DEC LR4 1 ;;
    BNZ LR4 full_chunk ;;
    {% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {{ gather('gather_tail', cr.ds_tail, 'LR5') }}
    ADD LR3 LR3 LR7 ; DEC LR11 1 ;;
    BNZ LR11 head ;;
    ADD LR8 LR8 {{ cr.input_chunks }} ; INC LR9 {{ (out0_d3 + 127) // 128 }} ; DEC LR1 1 ;;
    BNZ LR1 token ;;
    ADD LR9 LR9 LR10 ; BLT.S LR8 {{ cr.batch_end }} batch ;;
{% endif %}
    HALT ;;
