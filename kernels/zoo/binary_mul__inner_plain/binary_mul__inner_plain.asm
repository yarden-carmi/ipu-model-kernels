{# Scatter a source row directly into the packed, transposed destination. #}
{% set h = in0_d2 %}
{% set w = in0_d3 %}
{% set used = (h*w+127)//128 %}
{% set padded = 2*((h*w+255)//256) %}
{% set first = 5 if h == 56 else 0 %}
{% macro product(n) -%}
MULT.RC.VE LR0 LR4 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-n }}
{%- endmacro %}
{% macro group(row, y, length, x, n) %}
{% set dx = x-(8-n) %}
{% set dd = x*h+y-row*128-(8-n-first)*h %}
    SET LR8 {{ cr.src_lo }} ; SET LR9 {{ cr.src_hi }} ; SET LR10 {{ cr.dest_lo }} ;;
    SET LR11 {{ cr.dest_hi }} ; SET LR6 LR5 ; SET LR7 CR0 ;;
    ADDBI LRD8 {{ dx }} ; ADDBI LRD10 {{ dd }} ; INC LR6 {{ y }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% if length == 1 %}
    {{ product(n) }} ;;
{% else %}
    {{ product(n) }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR7 {{ [0,length-3]|max }} ;;
{% if length > 2 %}
g_{{ row }}_{{ y }}_{{ x }}:
    {{ product(n) }} ; ADDBI LRD10 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; DEC LR7 1 ; BNE LR7 CR0 g_{{ row }}_{{ y }}_{{ x }} ;;
{% endif %}
    {{ product(n) }} ; ADDBI LRD10 1 ;;
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SUB LR1 LR0 CR1 ; SUB LR3 LR0 CR1 ; SET LR5 CR0 ;;
scale_block:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
channel:
{% for row in range(used) %}
{% set g = namespace(y=0, lo=0, hi=-1) %}
{# Find the contiguous runs of source rows that contribute the same columns. #}
{% for band in range((h+28)//28) %}
{% for y in range(band*28, [h+1, (band+1)*28]|min) %}
{% set lo = [0, (128*row-y+h-1)//h]|max %}
{% set hi = [w-1, (128*row+127-y)//h]|min %}
{% if y == h or lo != g.lo or hi != g.hi %}
{% if g.hi >= g.lo and y > g.y %}
{% for x in range(g.lo,g.hi+1,8) %}
{{ group(row, g.y, y-g.y, x, [8,g.hi-x+1]|min) }}
{% endfor %}
{% endif %}
{% set g.y = y %}
{% set g.lo = lo %}
{% set g.hi = hi %}
{% endif %}
{% endfor %}
{% endfor %}
{{ store(cr.tail if row == used-1 else cr.valid) }}
{% endfor %}
{% if padded > used %}
{{ store(cr.empty) }}
{% endif %}
    ADD LR5 LR5 LR14 ; INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} done ;;
    INC.MODP2 LR4 CR1 7 ;;
    BNE LR4 CR0 channel ;;
    B scale_block ;;
done:
    HALT ;;
