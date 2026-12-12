{% if k == 64 %}
{% include 'half.asm' %}
{% else %}
{# For an unaligned head, clip the current query chunk without changing
   lane positions. Keys stay in their original rows. #}
{% set a = (in0_d2 + 127) // 128 %}
{% set d = (in1_d2 + 127) // 128 %}
{% set tiles = (n + 127) // 128 %}
{% set full = cr.bits6full ~ '.H' %}
{% macro add(reg, value, tmp='LR10') %}
{% if value >= -255 and value <= 255 %}
{% if value > 0 %} INC {{ reg }} {{ value }} ;;
{% elif value < 0 %} DEC {{ reg }} {{ -value }} ;;
{% endif %}
{% else %}
    SET {{ tmp }} CR0 ;;
{% for digit in range(16, -1, -1) %}
{% if (value|abs) // (4**digit) %}
{% if digit < 16 and (value|abs) // (4**(digit+1)) %}
    ADD {{ tmp }} {{ tmp }} {{ tmp }} ;;
    ADD {{ tmp }} {{ tmp }} {{ tmp }} ;;
{% endif %}
{% set part = ((value|abs) // (4**digit)) % 4 %}
{% if part %} INC {{ tmp }} {{ part }} ;; {% endif %}
{% endif %}
{% endfor %}
    {{ 'ADD' if value > 0 else 'SUB' }} {{ reg }} {{ reg }} {{ tmp }} ;;
{% endif %}
{% endmacro %}
{% macro dot(first, more, loop) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ;
    AGG.SUM{{ '.FIRST' if first else '' }} LR11 {{ full }} ; INC LR11 1 ;
    {% if more %} LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 LR14 ; BLT.S LR11 LR12 {{ loop }} ; {% endif %} ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR14 CR0 ;;
    {{ add('LR14',d) }}
head:
    SET LR6 LR1 ;;
query:
    SET LR7 LR2 ;;
    SET LR8 LR6 ; ADD LR9 LR3 {{ cr.k }} ;;
    SET LR13 LR6 ; DEC LR9 1 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
count_chunks:
    BLT.S LR9 LR12 prepare ;;
    DEC LR9 128 ; INC LR13 1 ; B count_chunks ;;
{% macro prepare_clip(label, first) %}
    SET LR12 CR0 ; SET LR9 CR0 ; SET LR5 CR0 ;;
    {% if first %} SET LR12 LR3 ;; {% endif %}
    INC LR5 128 ;;
    {% if k % 128 %} INC LR9 {{ k % 128 }} ;; {% endif %}
    ADD LR9 LR9 LR3 ;;
    BNE LR8 LR13 {{ label }}_full_end ;;
    BLT.S CR0 LR9 {{ label }}_nonzero_end ;;
    SET LR9 LR5 ;;
{{ label }}_nonzero_end:
    BGE.S LR5 LR9 {{ label }}_end_ready ;;
    DEC LR9 128 ; B {{ label }}_end_ready ;;
{{ label }}_full_end:
    SET LR9 LR5 ;;
{{ label }}_end_ready:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADDB LRD10 LR12 ;;
{{ label }}_copy:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD10 7 ; INC LR12 1 ;;
    ADDBI LRD10 1 ; BLT.S LR12 LR9 {{ label }}_copy ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_in0 }}.L {{ cr.masks }} {{ 'LR0' if first else 'LR5' }} ; {% if not first %} SET LR5 CR1 ; {% endif %} ;;
{% endmacro %}
prepare:
    {{ prepare_clip('clip_first',true) }}
    BEQ LR6 LR13 tile ; SET LR8 LR13 ;;
    {{ prepare_clip('clip_last',false) }}
tile:
    SET LR8 LR6 ; B first_chunk ;;
{% macro chunk(first) %}
{% set label = 'first' if first else 'more' %}
{{ label }}_chunk:
{% if first %}
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ; B {{ label }}_keys ;;
{% else %}
    BNE LR8 LR13 {{ label }}_raw ; SET LR5 CR1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.masks }} LR0 ; B {{ label }}_keys ;;
{{ label }}_raw:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
{% endif %}
{{ label }}_keys:
    SET LR9 LR7 ; SET LR11 CR0 ; SET LR12 LR2 ;;
    {{ add('LR12',(tiles-1)*128*d,'LR11') }}
    SUB LR9 LR8 LR6 ; SET LR11 CR0 ;;
    ADD LR9 LR9 LR7 ; DEC LR11 1 ; BGE.S LR7 LR12 {{ label }}_tail ;;
    SET LR12 CR0 ;;
    INC LR12 126 ; B {{ label }}_load ;;
{{ label }}_tail:
    SET LR12 {{ cr.n }} ;;
    {{ add('LR12',-(tiles-1)*128-2,'LR11') }}
    SET LR11 CR0 ;;
    DEC LR11 1 ;;
{{ label }}_load:
    LD.MULT R0 LR9 {{ cr.in1 }} ; DEC LR12 1 ; BGE.S LR11 LR12 {{ label }}_last ;;
{{ label }}_dot:
    {{ dot(first,true,label~'_dot') }}
{{ label }}_last:
    {{ dot(first,false,'') }}
    INC LR8 1 ; BNE LR8 LR13 more_chunk ;;
    B store ;;
{% endmacro %}
    {{ chunk(true) }}
    {{ chunk(false) }}
store:
    SET LR12 LR2 ;;
    {{ add('LR12',(tiles-1)*128*d) }}
    BGE.S LR7 LR12 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    {{ add('LR7',128*d) }}
    B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask_format }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR12 LR1 ;;
    {{ add('LR6',a) }}
    {{ add('LR12',m*a,'LR11') }}
    BLT.S LR6 LR12 query ;;
    SET LR12 CR0 ;;
    {{ add('LR12',b*m*tiles,'LR11') }}
    BEQ LR4 LR12 done ;;
    ADD LR3 LR3 {{ cr.k }} ; INC LR15 1 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
head_normalize:
    BLT.S LR3 LR12 head_normalized ;;
    DEC LR3 128 ; INC LR1 1 ; INC LR2 1 ; B head_normalize ;;
head_normalized:
    SET LR12 CR0 ;;
    {{ add('LR12',out0_d1,'LR11') }}
    BLT.S LR15 LR12 head ;;
    {{ add('LR1', (in0_d1*a if in0_d0 > 1 else 0) - out0_d1*k//128) }}
    {{ add('LR2', (in1_d1*d if in1_d0 > 1 else 0) - out0_d1*k//128) }}
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ; B head ;;
done:
    HALT ;;
{% endif %}
