{% set packed = n <= 64 %}
{% set chunks = (k+127)//128 %}
{% set staged = in1_d0 != 1 %}
{% set tiles = (n+127)//128 %}
{% macro num(reg, value, tmp) %}
    SET {{reg}} CR0 ;;
    {% for digit in (value|string) %}
    ADD {{reg}} {{reg}} {{reg}} ;;
    SET {{tmp}} {{reg}} ; ADD {{reg}} {{reg}} {{reg}} ;;
    ADD {{reg}} {{reg}} {{reg}} ;;
    ADD {{reg}} {{reg}} {{tmp}} ;;
    {% if digit != '0' %}INC {{reg}} {{digit}} ;;{% endif %}
    {% endfor %}
{% endmacro %}

{# Compact interleaved RHS chunks once per head. The singleton-batch
   layout already supplies native K vectors and bypasses this entirely. #}
{% macro gather(tag, width, half) %}
{{tag}}:
    LD.MULT R0 LR8 {{cr.in1}} ;;
    {% for block in range((width+7)//8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.RESHAPE LRD10 LRD12 0 ;
    {% if block %}ADDBI LRD12 8 ; ADDBI LRD10 {{32 if block%4 else 160}} ;{% endif %}
    {% if block%4 == 0 %}INC LR8 1 ;{% endif %}
    {% if loop.last %}ACTIVATE.QUANTIZE identity {{cr.ds}}.{{half}} {{cr.qf_in1}}.L {{cr.rhs}} LR9 ;
    {% elif block%4 == 3 %}LD.MULT R0 LR8 {{cr.in1}} ;{% endif %} ;;
    {% endfor %}
    INC LR9 1 ; {% if width>8 %}ADDBI LRD12 {{256-8*((width+7)//8-1)}} ;{% endif %}
    {% if ((width+7)//8-1)%4 %}ADDBI LRD10 {{256-32*(((width+7)//8-1)%4)}} ;{% endif %} ;;
{% endmacro %}

{% macro dot(pair, first) -%}
    {% set half = 'H' if chunks == 1 else 'L' %}
    MULT.RC.VV LR0 R0 0 LR0 {{cr.ds}}.{{half}} {{cr.qf_in0}}.L ; AGG.SUM{{'.FIRST' if first else ''}} LR10 {{cr.ds}}.{{half}} ; INC LR10 1 ;
    {% if pair %} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{cr.ds}}.{{half}} {{cr.qf_in0}}.L ; AGG.SUM{{'.FIRST' if first else ''}} LR11 {{cr.ds}}.{{half}} ; INC LR11 1 ;{% endif %}
{%- endmacro %}

{% macro columns(tag, pair, width, first) %}
{{tag}}:
    ADD LR14 LR4 LR13 ; ADD LR9 LR8 LR13 ; SET LR10 CR0 ;;
    LD.MULT R0 LR14 {{cr.in0}} ; DEC LR10 1 ; {% if pair %}ADD LR15 LR14 {{cr.arows}} ; SET LR11 CR0 ;{% endif %} ;;
    {% if pair %}LD.MULT R1 LR15 {{cr.in0}} ; INC LR11 {{width-1}} ;;{% endif %}
    LD.MULT.CYCLIC LR9 {{cr.rhs if staged else cr.in1}} LR0 ; SET LR12 CR0 ;;
    {% if width > 1 %}
    INC LR12 {{width-2}} ;;
{{tag}}_loop:
    {{dot(pair, first)}} ADD LR9 LR9 {{cr.bstep}} ; LD.MULT.CYCLIC LR9 {{cr.rhs if staged else cr.in1}} LR0 ; BLT.S LR10 LR12 {{tag}}_loop ;;
    {% endif %}
    {{dot(pair, first)}} ADD LR9 LR9 {{cr.bstep}} ;;
{% endmacro %}

{% macro reduce(tag, pair, width, half) %}
    SET LR13 CR0 ;;
    {{columns(tag~'_first', pair, width, true)}}
    {% if chunks > 1 %}
    INC LR13 1 ;;
    {{columns(tag~'_more', pair, width, false)}}
    INC LR13 1 ;;
    BLT.S LR13 {{cr.arows}} {{tag}}_more ;;
    DEC LR13 1 ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outmask}}.{{half}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {{num('LR6',in0_d0,'LR7')}}
group:
    SET LR3 {{cr.in0_d1}} ;;
head:
{% if staged %}
    {{num('LR14',n,'LR7')}}
    SET LR7 LR1 ; SET LR9 CR0 ;;
    {% if in1_d0 == 4 %}
    {{num('LR10',201851904,'LR8')}}
    {{num('LR11',471340048,'LR8')}}
    {{num('LR12',50462976,'LR8')}}
    {{num('LR13',117835012,'LR8')}}
    SET LR8 CR0 ;;
    INC LR8 4 ;;
    SUB LR8 LR8 LR6 ;;
    ADDB LRD10 LR8 ;;
stage_column:
    SET LR8 LR7 ; SET LR15 {{cr.arows}} ;;
    {% if k%128 and chunks>1 %}DEC LR15 1 ;;{% endif %}
    {% if k>=128 %}
    {{gather('stage_full',128,'L')}}
    DEC LR15 1 ; BNE LR15 CR1 stage_full ;;
    {% endif %}
    {% if k%128 %}{{gather('stage_tail',k%128,'H')}}{% endif %}
    {% else %}
    {{num('LR10',in0_d0,'LR8')}}
    SUB LR10 LR10 LR6 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
stage_batch_row:
    BLT.S LR10 LR15 stage_column ;;
    DEC LR10 128 ; INC LR7 1 ; B stage_batch_row ;;
stage_column:
    SET LR8 LR7 ; SET LR11 {{cr.arows}} ;;
    {% if k%128 and chunks>1 %}DEC LR11 1 ;;{% endif %}
    {% macro scalar(tag,width,half) %}
{{tag}}:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    LD.MULT R0 LR8 {{cr.in1}} ;;
    {% if width>1 %}
    INC LR15 {{width-1}} ;;
{{tag}}_loop:
    {# One physical group per K; take only the lane for this batch. #}
    MULT.EE LR10 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.RESHAPE LRD10 LRD12 7 ; DEC LR15 1 ; ADD LR8 LR8 {{cr.bpitch}} ; LD.MULT R0 LR8 {{cr.in1}} ;;
    ADDBI LRD12 1 ; BNE LR15 CR0 {{tag}}_loop ;;
    {% endif %}
    MULT.EE LR10 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR8 LR8 {{cr.bpitch}} ; ACTIVATE.QUANTIZE identity {{cr.ds}}.{{half}} {{cr.qf_in1}}.L {{cr.rhs}} LR9 ;;
    INC LR9 1 ;;
    {% endmacro %}
    {% if k>=128 %}
    {{scalar('stage_full',128,'L')}}
    DEC LR11 1 ; BNE LR11 CR1 stage_full ;;
    {% endif %}
    {% if k%128 %}{{scalar('stage_tail',k%128,'H')}}{% endif %}
    {% endif %}
    ADD LR7 LR7 {{cr.bpitch}} ; DEC LR14 1 ; BNE LR14 CR1 stage_column ;;
{% endif %}
    SET LR7 {{cr.m}} ;;
row:
    SET LR8 {{'LR0' if staged else 'LR1'}} ;;
{% if packed %}
    {% if m%2 and m>1 %}BEQ LR7 CR1 single ;;{% endif %}
    {% if m>1 %}
    {{reduce('pair',true,n,'L')}}
    ADD LR4 LR4 {{cr.arows}} ; DEC LR7 2 ;;
    ADD LR4 LR4 {{cr.arows}} ;;
    BNE LR7 CR0 row ;;
    B next_head ;;
    {% endif %}
    {% if m%2 %}
single:
    {{reduce('tail',false,n,'H')}}
    ADD LR4 LR4 {{cr.arows}} ;;
    {% endif %}
{% else %}
    {% if tiles>1 %}
    {{num('LR11',tiles-1,'LR15')}}
full_tile:
    {{reduce('wide',false,128,'L')}}
    SUB LR8 LR9 LR13 ; DEC LR11 1 ; BNE LR11 CR1 full_tile ;;
    {% endif %}
    {{reduce('last',false,(n-1)%128+1,'H')}}
    ADD LR4 LR4 {{cr.arows}} ; DEC LR7 1 ; BNE LR7 CR1 row ;;
{% endif %}
next_head:
    ADD LR1 LR1 LR2 ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    SUB LR1 LR1 LR2 ;;
    {% if in1_d0 == 1 %}{% set pitch = chunks %}{% elif in1_d0 == 4 %}{% set pitch = 2*((in1_d1+63)//64) %}{% else %}{% set pitch = in1_d1*((in1_d0+127)//128) %}{% endif %}
    {{num('LR3',(in0_d1-1)*n*pitch,'LR7')}}
    SUB LR1 LR1 LR3 ; DEC LR6 1 ; BNE LR6 CR1 group ;;
    HALT ;;
