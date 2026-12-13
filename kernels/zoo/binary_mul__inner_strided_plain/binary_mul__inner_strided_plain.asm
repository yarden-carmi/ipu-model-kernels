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

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    {# Generate the broadcast 1/sqrt(head width) coefficient once. #}
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
    {% if out0_d3 > 1 %}
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD
    ; INC LR4 1 ; BLT.S LR4 LR7 scale_loop ;;
    {% endif %}
    {{ lut(cr.lut_rsqrt) }}
    ACTIVATE.QUANTIZE rsqrt {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; DEC LR3 1 ;;

{% if out0_d3 <= 128 and out0_d1 <= 8 %}
    {# Each head's lane window is invariant across all input tokens. #}
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    {% macro head(h) %}
    {% set row = h * out0_d3 // 128 %}
    {% set lane = h * out0_d3 % 128 %}
    {% set width = out0_d3 %}
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    INC LR6 {{ lane }} ;;
    INC LR2 {{ row }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
head_{{ h }}:
    {% if lane % 16 <= 3 or lane % 16 >= 13 %}
    {% if lane + width > 128 %}
    SET LR5 LR2 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR9 ;;
    {% endif %}
    {{ product('LR6') }} ; ACC.ADD.FIRST ; {{ store(cr.ds_tail) }} ; INC LR3 1 ; BGE.S LR4 {{ cr.tokens_last }} end_{{ h }} ;;
    {% else %}
    {% for part in range(2) %}
    {% set first = [width, 128 - lane] | min %}
    {% set count = first if part == 0 else width - first %}
    {% set src = lane if part == 0 else 0 %}
    {% set dst = 0 if part == 0 else first %}
    {% if count %}
    SET LR12 LR10 ; SET LR13 LR11 {% if not part and first < width %}; ADD LR5 LR2 CR1{% endif %} ;;
    SET LR14 LR10 ; SET LR15 LR11 ;;
    {% for i in range((count + 7) // 8) %}
    {% set n = [8, count - 8*i] | min %}
    {% set step = (src if loop.first else 8) - (8-n) %}
    {% set dstep = (dst if loop.first else 8) - (8-n) %}
    {{ product() }} ; ACC.RESHAPE LRD12 LRD14 {{ 8-n }} ; ADDBI LRD12 {{ step }} ; ADDBI LRD14 {{ dstep }}
    {% if loop.last %}
    {% if part or count == width %}; {{ store(cr.ds_tail) }} ; INC LR3 1 ; BGE.S LR4 {{ cr.tokens_last }} end_{{ h }}
    {% else %}; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0{% endif %}
    {% endif %} ;;
    {% endfor %}
    {% endif %}
    {% endfor %}
    {% endif %}
    ADD LR2 LR2 {{ cr.row_stride }} ; INC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; B head_{{ h }} ;;
end_{{ h }}:
    {% endmacro %}
    {% for h in range(out0_d1) %}
    {{ head(h) }}
    {% endfor %}
{% else %}
    {# General heads: remember the source row and lane at each head start. #}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
next_head:
    SET LR1 LR8 ; SET LR4 CR0 ;;
token:
    SET LR2 LR1 ; SET LR6 LR9 ; SET LR7 {{ cr.full_rows }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% macro gather(tag, count, ds) %}
    SET LR5 {{ count }} ; SET LR13 CR0 ; SET LR15 CR0 ;;
    ADDB LRD12 LR6 ;;
{{ tag }}:
    {{ product() }} ; ACC.RESHAPE LRD12 LRD14 7 ; DEC LR5 1 ;;
    INC LR6 1 ; BEQ LR5 CR0 {{ tag }}_store ;;
    BGE.S LR6 LR11 {{ tag }}_wrap ;;
    ADDBI LRD12 1 ; ADDBI LRD14 1 ; B {{ tag }} ;;
{{ tag }}_wrap:
    INC LR2 1 ; SET LR6 CR0 ; SET LR13 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    ADDBI LRD14 1 ; B {{ tag }} ;;
{{ tag }}_store:
    {{ store(ds) }} ; INC LR3 1 ;;
    {% endmacro %}
    {% if out0_d3 > 128 %}
full_chunk:
    {{ gather('full_lane', 'LR11', cr.ds_full) }}
    BNE LR6 LR11 full_ready ;;
    INC LR2 1 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
full_ready:
    DEC LR7 1 ; BLT.S CR1 LR7 full_chunk ;;
    {% endif %}
    {{ gather('tail_lane', cr.tail, cr.ds_tail) }}
    ADD LR1 LR1 {{ cr.row_stride }} ; INC LR4 1 ; BLT.S LR4 {{ cr.tokens_last }} token ;;
    INC LR10 1 ;;
    BGE.S LR10 {{ cr.out0_d1 }} finish ;;
    INC LR8 {{ out0_d3 // 128 }} ; INC LR9 {{ out0_d3 % 128 }} ;;
    BLT.S LR9 LR11 next_head ;;
    INC LR8 1 ; DEC LR9 128 ; B next_head ;;
finish:
{% endif %}
    HALT ;;
