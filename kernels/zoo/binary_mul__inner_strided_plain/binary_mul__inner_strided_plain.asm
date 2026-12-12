{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_full ~ '.L' %}
{% set tail = (out0_d3 - 1) % 128 + 1 %}
{% set chunks = (out0_d3 + 127) // 128 %}
{% macro product() -%}
    MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }}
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

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    {# Synthesize 1/sqrt(head width) using the seed's LUT sequence. #}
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

{# Read adjacent feature rows into the cyclic window. Aligned heads can
   store the product directly; other heads gather eight lanes per word. #}
{% macro chunk(label, n, ds) %}
    SET LR14 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    BEQ LR2 {{ cr.lastrow }} {{ label }}_ready ;;
    ADD LR4 LR2 CR1 ; INC LR14 128 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR14 ;;
{{ label }}_ready:
    {% if out0_d3 % 16 == 0 %}
    SET LR14 LR7 ;;
    {{ product() }} ; ACC.ADD.FIRST ; {{ store(ds) }} ; INC LR3 1 ;;
    {% else %}
    SET LR15 LR7 ;;
    INC.MODP2 LR15 CR0 4 ;;
    SUB LR14 LR7 LR15 ;;
    SET LR12 {{ cr.lanes_lo }} ; SET LR13 {{ cr.lanes_hi }} ;;
    ADDB LRD12 LR15 ; SET LR10 {{ cr.lanes_lo }} ; SET LR11 {{ cr.lanes_hi }} ;;
    {% for group in range((n + 7) // 8) %}
    {% if group and group % 2 == 0 %}
    INC LR14 16 ;;
    {% endif %}
    {{ product() }} ; ACC.RESHAPE LRD12 LRD10 0
    {% if group % 2 == 1 %}; ADDBI LRD12 8{% elif group % 2 == 0 and group %} ; ADDBI LRD12 -8{% endif %}
    {% if group %}; ADDBI LRD10 8{% endif %}
    {% if loop.last %}; {{ store(ds) }} ; INC LR3 1{% endif %} ;;
    {% endfor %}
    {% endif %}
{% endmacro %}

{% if chunks == 1 and out0_d3 % 16 == 0 and out0_d1 <= 32 %}
{# A head at a legal cyclic offset needs no reshape. Stream its tokens,
   prefetching the next token in the multiply word. A crossing head uses
   the adjacent slot for the right-hand fragment. #}
{% macro stream(h) %}
    {% set feature = h * out0_d3 %}
    {% set lane = feature % 128 %}
    {% set cross = lane + out0_d3 > 128 %}
    SET LR2 LR5 ; SET LR14 CR0 ; SET LR8 CR0 ;;
    {% if feature // 128 %}INC LR2 {{ feature // 128 }} ;{% endif %}
    {% if lane %}INC LR14 {{ lane }} ;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if cross %}
    ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR15 ;;
    {% endif %}
    {% if out0_d2 > 1 %}
    {% if out0_d2 > 2 %}INC LR8 {{ out0_d2 - 2 }} ;;{% endif %}
stream_{{ h }}:
    {{ product() }} ; ACC.ADD.FIRST ; {{ store(cr.ds_tail) }}
    ; INC LR3 1 ; ADD LR2 LR2 {{ cr.tokenstride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0
    {% if not cross %}; DEC LR8 1 ; BLT.S CR0 LR8 stream_{{ h }}{% endif %} ;;
    {% if cross %}
    ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR15 ; DEC LR8 1 ; BLT.S CR0 LR8 stream_{{ h }} ;;
    {% endif %}
    {% endif %}
    {{ product() }} ; ACC.ADD.FIRST ; {{ store(cr.ds_tail) }} ; INC LR3 1 ;;
{% endmacro %}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    {% for h in range(out0_d1) %}
    {{ stream(h) }}
    {% endfor %}
{% else %}
batch:
    SET LR1 LR5 ; SET LR7 CR0 ; SET LR6 CR0 ;;
    {% if out0_d1 > 1 %}INC LR6 {{ out0_d1 - 1 }} ;;{% endif %}
head:
    SET LR2 LR1 ; SET LR8 CR0 ;;
    {% if out0_d2 > 1 %}INC LR8 {{ out0_d2 - 1 }} ;;{% endif %}
token:
    {% if chunks > 1 %}
    SET LR9 CR0 ;;
    {% if chunks > 2 %}INC LR9 {{ chunks - 2 }} ;;{% endif %}
full_chunk:
    {{ chunk('full', 128, cr.ds_full) }}
    INC LR2 1 ; DEC LR9 1 ; BLT.S CR0 LR9 full_chunk ;;
    {% endif %}
    {{ chunk('tail', tail, cr.ds_tail) }}
    {% if chunks > 1 %}DEC LR2 {{ chunks - 1 }} ;;{% endif %}
    ADD LR2 LR2 {{ cr.tokenstride }} ; DEC LR8 1 ; BLT.S CR0 LR8 token ;;
    BEQ LR6 CR0 next_batch ;;
    INC LR1 {{ out0_d3 // 128 }} ; INC LR7 {{ out0_d3 % 128 }} ; DEC LR6 1 ;;
    SET LR4 CR0 ;;
    INC LR4 128 ;;
    BLT.S LR7 LR4 head ;;
    INC LR1 1 ; DEC LR7 128 ; B head ;;
next_batch:
{% endif %}
    ADD LR5 LR5 {{ cr.batchstride }} ;;
    BGE.S {{ cr.lastrow }} LR5 batch ;;
    HALT ;;
