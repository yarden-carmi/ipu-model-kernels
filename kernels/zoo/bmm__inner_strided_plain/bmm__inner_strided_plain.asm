{# Keep the query in the cyclic register and reduce each key dot directly
   into its output lane. Neither operand is transposed or requantized. #}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for byte in range(4) %}
{% if byte and value >= 256 ** (4-byte) %}
{% for bit in range(8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% set digit = (value // (256 ** (3-byte))) % 256 %}
{% if digit %}    INC {{ reg }} {{ digit }} ;;{% endif %}
{% endfor %}
{% endmacro %}

{% macro dot(idx, mask, half, first=true) -%}
    MULT.RC.VV {{ idx }} R0 {{ mask }} LR0 {{ cr.dotds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR8 {{ cr.dotds }}.{{ half }}
{%- endmacro %}

{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}

{% macro mask_setup() %}
    {# Build one mask row: slot 0 selects the odd key, slot 2 is all ones.
       A 6 seed is obtained by clipping a masked +inf lane. Values just above
       4 and at -63/16 encode as bytes 00 and FF in signed e1 at scale 4. #}
    SET LR0 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR2 CR1 ; SET LR1 CR0 ;;
    MULT.EE LR0 CR0 0 LR2 {{ cr.maskfmt }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.outds }}.L {{ cr.maskfmt }}.H {{ cr.maskrow }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.maskrow }} ;;
    MULT.EE LR0 {{ cr.mask_ones }} 0 LR0 {{ cr.outds }}.L {{ cr.maskfmt }}.H ; ACC.ADD.FIRST ;;
    MULT.EE LR0 {{ cr.mask_zeros }} 0 LR0 {{ cr.outds }}.L {{ cr.maskfmt }}.H ; ACC.RESHAPE LRD0 LRD4 {{ 8-k//8 }} ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ cr.maskfmt }}.H {{ cr.maskrow }} LR0 ;;
    LD.MASK LR0 {{ cr.maskrow }} ;;
{% endmacro %}

{% macro columns(tag, width, ds) %}
    SET LR8 CR0 ;;
    DEC LR8 1 ; LD.MULT R0 LR3 {{ cr.in1 }} ; ADD LR3 LR3 {{ cr.bstep }} ;;
{% if width <= 64 %}
{% for pair in range(width // 2) %}
    {{ dot('LR6',2,'L') }} ; INC LR8 1 ;;
    {{ dot('LR7',0,'H') }} ; INC LR8 1 {% if not loop.last or width % 2 %}; LD.MULT R0 LR3 {{ cr.in1 }} ; ADD LR3 LR3 {{ cr.bstep }} {% else %}; {{ store(ds) }} ; INC LR1 1 {% endif %};;
{% endfor %}
{% else %}
    {{ imm('LR9',2*(width//2-2)) }}
{{ tag }}_pair:
    {{ dot('LR6',2,'L') }} ; INC LR8 1 ;;
    {{ dot('LR7',0,'H') }} ; INC LR8 1 ; LD.MULT R0 LR3 {{ cr.in1 }} ; ADD LR3 LR3 {{ cr.bstep }} ; BLT.S LR8 LR9 {{ tag }}_pair ;;
    {{ dot('LR6',2,'L') }} ; INC LR8 1 ;;
    {{ dot('LR7',0,'H') }} ; INC LR8 1 {% if width % 2 %}; LD.MULT R0 LR3 {{ cr.in1 }} ; ADD LR3 LR3 {{ cr.bstep }} {% else %}; {{ store(ds) }} ; INC LR1 1 {% endif %};;
{% endif %}
{% if width % 2 %}
    {{ dot('LR6',2,'L') }} ; INC LR8 1 ; {{ store(ds) }} ; INC LR1 1 ;;
{% endif %}
{% endmacro %}

    {{ mask_setup() }}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SUB LR4 LR4 {{ cr.bstep }} ;;
    {{ imm('LR13',in1_d0*in1_d1) }}
    {{ imm('LR10',in1_d1) }}
    {{ imm('LR12',256) }}
    {{ imm('LR14',k) }}
    DEC LR1 1 ; SET LR6 CR0 ; SET LR5 CR0 ;;
    INC LR6 128 ; INC LR5 128 ;;
head:
    {{ imm('LR11',m) }}
query:
    SET LR3 LR4 ; SUB LR7 LR6 LR14 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ;;
{% if n >= 128 %}
    {{ imm('LR15', n//128) }}
tiles:
    {{ columns('full',128,'L') }}
    DEC LR15 1 ; BNE LR15 CR1 tiles ;;
{% endif %}
{% if n % 128 %}
    {{ columns('tail',n%128,'H') }}
{% endif %}
    INC LR6 {{ k }} ;;
    BLT.S LR6 LR12 query_next ;;
    DEC LR6 128 ; INC LR2 1 ;;
query_next:
    DEC LR11 1 ; BNE LR11 CR1 query ;;
    SET LR4 LR3 ; DEC LR13 1 ; DEC LR10 1 ; BEQ LR13 CR1 finish ;;
    BNE LR10 CR0 head ;;
    {# A separate stored outer plane may include unused query elements. #}
    {{ imm('LR9',in0_d1*((in0_d2+127)//128)-(in1_d1*m*k)//128) }}
    ADD LR2 LR2 LR9 ; SET LR6 LR5 ;;
    {{ imm('LR10',in1_d1) }}
    B head ;;
finish:
    HALT ;;
