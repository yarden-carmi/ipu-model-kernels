{# Gather the scalar RHS rows into K vectors once per head. Then reuse those
   vectors for dot products, consuming two queries per RHS load when packed. #}
{% set packed = false %}
{% set chunks = (k+127)//128 %}
{% set bstride = ((in1_d2+1023)//1024)*8 %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [28,21,14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 128 %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
{% endmacro %}

{% if n in [16,32,64,128] %}
{# Aligned heads can stream the original RHS vectors without requantizing. #}
{% macro vector_chunk(tag, width, first) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
{% if width > 1 %}
    {{ num('LR12',width-3 if width > 2 else 0) }}
    MULT.RC.VE LR3 LR10 0 LR0 {{ cr.out_width }}.H {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; ADD LR2 LR2 LR13 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
{% if width > 2 %}
{{ tag }}:
    MULT.RC.VE LR3 LR10 0 LR0 {{ cr.out_width }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; ADD LR2 LR2 LR13 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; BLT.S LR10 LR12 {{ tag }} ;;
{% endif %}
    MULT.RC.VE LR3 LR10 0 LR0 {{ cr.out_width }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; ADD LR2 LR2 LR13 ; INC LR9 1 ;;
{% else %}
    MULT.RC.VE LR3 LR10 0 LR0 {{ cr.out_width }}.H {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; ADD LR2 LR2 LR13 ; INC LR9 1 ;;
{% endif %}
{% endmacro %}
    {{ num('LR4',in0_d0) }}
    {{ num('LR13',bstride) }}
    DEC LR7 1 ;;
vector_group:
    {{ num('LR5',in0_d1) }}
vector_head:
    {{ num('LR8',m) }}
vector_query:
    SET LR9 LR6 ; SET LR2 LR1 ;;
{% if chunks > 1 %}
    {{ vector_chunk('vector_first',128,true) }}
{% if chunks > 2 %}
    {{ num('LR11',chunks-2) }}
vector_middle:
    {{ vector_chunk('vector_full',128,false) }}
    DEC LR11 1 ; BNE LR11 CR1 vector_middle ;;
{% endif %}
{% endif %}
    {{ vector_chunk('vector_tail',(k-1)%128+1,chunks == 1) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; ADD LR6 LR6 {{ cr.astride }} ; DEC LR8 1 ; BNE LR8 CR1 vector_query ;;
    {{ num('LR14',n) }}
    INC.MODP2 LR3 LR14 7 ;;
    BNE LR3 CR0 vector_next ;;
    INC LR1 1 ;;
vector_next:
    DEC LR5 1 ; BNE LR5 CR1 vector_head ;;
    DEC LR4 1 ; BEQ LR4 CR1 vector_done ;;
    {{ num('LR14',in1_d1*bstride-(in0_d1*n)//128) }}
    ADD LR1 LR1 LR14 ; SET LR3 CR0 ; B vector_group ;;
vector_done:
    HALT ;;
{% else %}
{% macro gather(tag, width, half) %}
    SET LR12 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ; ADD LR2 LR2 LR8 ; DEC LR12 1 ;;
{% if width > 1 %}
    {{ num('LR13',width-2) }}
    DEC LR13 1 ;;
{{ tag }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR12 {{ cr.one }}.L ;
    LD.MULT R0 LR2 {{ cr.in1 }} ; ADD LR2 LR2 LR8 ; INC LR12 1 ; BLT.S LR12 LR13 {{ tag }} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR12 {{ cr.one }}.L ; INC LR12 1 ; INC LR9 1 ;
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.{{ half }} {{ cr.qf_in1 }}.L {{ cr.rhs }} LR9 ;;
{% endmacro %}

{% macro product(slot, half, first) -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR12 {{ cr.widths }}.{{ half }} ;
{%- endmacro %}
{% macro cols(tag, width, half, first, pair) %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
{% if pair %}
    ADD LR14 LR9 {{ cr.astride }} ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR15 ;;
{% endif %}
    SET LR14 LR10 ; SET LR12 CR0 ; LD.MULT R0 LR14 {{ cr.rhs }} ;;
{% if pair %}
    SET LR12 {{ cr.tile_end }} ;;
{% else %}
    DEC LR12 1 ;;
{% endif %}
{% if width > 1 %}
    {{ num('LR13',width-1) }}
{{ tag }}:
{% if pair %}
    {{ product('LR0',half,first) }} SUB LR12 LR12 {{ cr.tile_end }} ;;
    {{ product('LR15',half,first) }} ADD LR12 LR12 {{ cr.chunkcount }}.H ;
{% else %}
    {{ product('LR0',half,first) }} INC LR12 1 ;
{% endif %}
    ADD LR14 LR14 {{ cr.chunkcount }}.L ; LD.MULT R0 LR14 {{ cr.rhs }} ; DEC LR13 1 ; BNE LR13 CR1 {{ tag }} ;;
{% endif %}
{% if pair %}
    {{ product('LR0',half,first) }} SUB LR12 LR12 {{ cr.tile_end }} ;;
    {{ product('LR15',half,first) }} ADD LR12 LR12 {{ cr.chunkcount }}.H ; INC LR9 1 ;;
{% else %}
    {{ product('LR0',half,first) }} INC LR12 1 ; INC LR9 1 ;;
{% endif %}
{% endmacro %}

{% macro dot(tag, width, pair) %}
    SET LR9 LR6 ; SET LR10 {{ 'CR0' if packed else 'LR15' }} ;;
{% if chunks > 1 %}
    {{ cols(tag ~ '_first',width,'L',true,pair) }}
    INC LR10 1 ;;
{% if chunks > 2 %}
    {{ num('LR11',chunks-2) }}
{{ tag }}_middle:
    {{ cols(tag ~ '_full',width,'L',false,pair) }}
    INC LR10 1 ; DEC LR11 1 ; BNE LR11 CR1 {{ tag }}_middle ;;
{% endif %}
{% endif %}
    {{ cols(tag ~ '_tail',width,'H',chunks == 1,pair) }}
{% endmacro %}

    DEC LR7 1 ;;
    {{ num('LR4',in0_d0) }}
group:
    {{ num('LR5',in0_d1) }}
head:
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
    {{ num('LR10',n) }}
    {{ num('LR8',bstride) }}
gather_column:
    SUB LR2 LR1 LR8 ;;
{% if chunks > 1 %}
    {{ num('LR11',chunks-1) }}
gather_full:
    {{ gather('gather_128',128,'L') }}
    DEC LR11 1 ; BNE LR11 CR1 gather_full ;;
{% endif %}
    {{ gather('gather_tail',(k-1)%128+1,'H') }}
    INC.MODP2 LR3 CR1 7 ;;
    BNE LR3 CR0 gather_next ;;
    INC LR1 1 ;;
gather_next:
    DEC LR10 1 ; BNE LR10 CR1 gather_column ;;

{% if packed %}
    {{ num('LR8',m) }}
    {{ num('LR15',128) }}
{% if m >= 2 %}
query_pair:
    {{ dot('pair',n,true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
    ADD LR6 LR6 {{ cr.astride }} ; DEC LR8 2 ;;
    ADD LR6 LR6 {{ cr.astride }} ; BLT.S CR1 LR8 query_pair ;;
{% endif %}
{% if m % 2 %}
    {{ dot('odd',n,false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; ADD LR6 LR6 {{ cr.astride }} ;;
{% endif %}
{% else %}
    {{ num('LR8',m) }}
query:
    SET LR15 CR0 ;;
{% if n > 128 %}
output_tile:
    {{ dot('wide',128,false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; ADD LR15 LR15 {{ cr.tile_stride }} ;;
    BLT.S LR15 {{ cr.tile_end }} output_tile ;;
{% endif %}
    {{ dot('last',(n-1)%128+1,false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; ADD LR6 LR6 {{ cr.astride }} ; DEC LR8 1 ; BNE LR8 CR1 query ;;
{% endif %}
    DEC LR5 1 ; BNE LR5 CR1 head ;;
    DEC LR4 1 ; BEQ LR4 CR1 done ;;
    {{ num('LR8',in1_d1*bstride-(in0_d1*n)//128) }}
    ADD LR1 LR1 LR8 ;;
    SET LR3 CR0 ;;
    B group ;;
done:
    HALT ;;
{% endif %}
