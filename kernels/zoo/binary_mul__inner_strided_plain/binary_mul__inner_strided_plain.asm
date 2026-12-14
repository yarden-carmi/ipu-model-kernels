{% set width = out0_d3 %}
{% set heads = out0_d1 %}
{# Expand the shared scale once. Its even lanes are zero, so the product
   can accumulate into the interleaved output without touching the bypass. #}
{% macro scatter(mult, odd=false, ahead='', finish='') %}
    SET LR4 LR8 ; SET LR5 LR9 ; SET LR6 LR10 ;;
    SET LR7 LR11 ;;
{% for block in range(width // 8) %}
    {{ mult }} ; ACC.RESHAPE LRD4 LRD6 0
    {%- if not loop.first %} ; ADDBI LRD4 8 ; ADDBI LRD6 16{% elif odd %} ; ADDBI LRD6 1{% endif %}
    {%- if loop.first and ahead %} ; {{ ahead }}{% endif %}
    {%- if loop.last and finish %} ; {{ finish }}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro head(second=false, advance=true, branch='') %}
    {{ scatter('MULT.RC.VE LR14 CR1 0 LR0 ' ~ cr.full ~ '.L ' ~ cr.qf_in3 ~ '.L',
               ahead='' if second else 'LD.MULT.CYCLIC LR2 ' ~ cr.in0 ~ ' LR0',
               finish='LD.MULT.CYCLIC LR3 ' ~ cr.in2 ~ ' LR14') }}
    {{ scatter('MULT.RC.VE LR14 CR1 0 LR0 ' ~ cr.full ~ '.L ' ~ cr.qf_in2 ~ '.L', true) }}
    MULT.RC.VV {{ 'LR15' if second else 'LR0' }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR13 1
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13
    {%- if advance %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in3 }} LR14{% endif %}
    {%- if second or width == 64 %} ; INC LR2 1{% endif %}
    {%- if branch %} ; {{ branch }}{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR13 1 ; INC LR14 128 ;;
    {{ scatter('MULT.VE LR0 CR1 0 LR0 ' ~ cr.full ~ '.L ' ~ cr.qf_in1 ~ '.L', true,
               finish='ACTIVATE.QUANTIZE identity ' ~ cr.tail ~ '.L ' ~ cr.qf_in1 ~ '.L ' ~ cr.scale ~ ' LR0 ; LD.MULT.CYCLIC LR3 ' ~ cr.in3 ~ ' LR14') }}
    LD.MULT R0 LR0 {{ cr.scale }} ; INC LR15 64 ;;
{% if heads <= (512 - 16) // (width // 4 + 6) and heads <= 32 %}
{% for h in range(heads) %}
    {{ head(width == 32 and h % 2 == 1, not loop.last) }}
{% endfor %}
{% else %}
pairs:
    {{ head() }}
    {{ head(width == 32, branch='BLT.S LR13 LR12 pairs') }}
{% if heads % 2 %}
    {{ head(advance=false) }}
{% else %}
    {{ head() }}
    {{ head(width == 32, advance=false) }}
{% endif %}
{% endif %}
    HALT ;;
