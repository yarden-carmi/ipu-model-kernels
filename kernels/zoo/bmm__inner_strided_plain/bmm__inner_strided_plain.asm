{# Seed's streamed outer product, broadcasting the query from its packed slot. #}
{% set paired = n == 64 and in1_d1 == 64 %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for digit in (value | string) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    SET LR15 {{ reg }} ; ADD {{ reg }} {{ reg }} {{ reg }} ;;
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    ADD {{ reg }} {{ reg }} LR15 ;;
    INC {{ reg }} {{ digit }} ;;
    {% endfor %}
{% endmacro %}
{% macro mac(first, high) -%}
    MULT.RC.VE {{ 'LR10' if high else 'LR0' }} LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load(high) -%}
    LD.MULT.CYCLIC LR6 {{ cr.clean if paired else cr.in1 }} {{ 'LR9' if high else 'LR0' }} ;
{%- endmacro %}
{% macro chunk(tag, start, count, first, high) %}
    SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    INC LR7 {{ start }} ; INC LR8 {{ start+count-3 if count > 2 else start }} ; {{ load(high) }} ;;
    {% if count > 1 %}
    DEC LR7 1 ;;
    {{ mac(first, high) }} INC LR7 1 ; ADD LR6 LR6 {{ cr.brows }} ; {{ load(high) }} ;;
    {% if count > 2 %}
{{ tag }}:
    {{ mac(false, high) }} INC LR7 1 ; ADD LR6 LR6 {{ cr.brows }} ; {{ load(high) }} BLT.S LR7 LR8 {{ tag }} ;;
    {% endif %}
    {% endif %}
    {{ mac(first and count == 1, high) }} ADD LR6 LR6 {{ cr.brows }} ; {% if count > 1 %} INC LR7 1 ; {% endif %} ;;
{% endmacro %}
{% macro head(tag, slot, first, high) %}
    {% set start = 0 %}
    {% set initial = [128-start,k]|min %}
    {% set middle = (k-initial)//128 %}
    {% set tail = (k-initial)%128 %}
    SET LR11 LR1 ;;
    {{ chunk(tag ~ '_initial',start,initial,first,high) }}
    {% if middle %}
    {{ num('LR13',middle) }}
{{ tag }}_middle:
    INC LR11 1 ;;
    {{ chunk(tag ~ '_full',0,128,false,high) }}
    DEC LR13 1 ; BNE LR13 CR1 {{ tag }}_middle ;;
    {% endif %}
    {% if tail %}
    INC LR11 1 ;;
    {{ chunk(tag ~ '_tail',0,tail,false,high) }}
    {% endif %}
{% endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;
{%- endmacro %}
{% macro pack(tag, heads) %}
    SET LR6 LR14 ;;
    {% for s in range(heads) %}
    {{ head(tag ~ '_' ~ s,s,s%2==0,s%2==1) }}
    {% if s%2==1 %}
    {{ store('L') }} INC LR3 1 ;;
    {% elif s == heads-1 %}
    {{ store('H') }} INC LR3 1 ;;
    {% endif %}
    ADD LR1 LR1 {{ cr.arows }} ;;
    {% endfor %}
    {% if heads <= 2 %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ store('L') }} INC LR3 1 ;;
    {% endif %}
    ADD LR14 LR14 {{ cr.pack_b }} ;;
{% endmacro %}

{% set start_b = ((in1_d2-in0_d1*k)//2)*((in1_d1+127)//128) %}
{% if paired %}
    {# Inactive NX8 bytes are not necessarily numeric zero when a shifted
       multiply reads them. Encode the upper half as active zeroes. #}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    {{ num('LR2',start_b) }}
    SET LR4 LR2 ;;
    {{ num('LR7',in0_d0) }}
clean_group:
    SET LR6 LR4 ;;
    DEC LR6 1 ;;
    {{ num('LR5',in0_d1*k) }}
clean_rhs:
    LD.MULT R0 LR6 {{ cr.in1 }} ; MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR0 ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in1 }}.L {{ cr.clean }} LR6 ; DEC LR5 1 ; BNE LR5 CR1 clean_rhs ;;
    ADD LR4 LR4 {{ cr.rhs_pitch }} ; DEC LR7 1 ; BNE LR7 CR1 clean_group ;;
    SET LR3 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    DEC LR3 1 ;;
    INC LR9 128 ; INC LR10 64 ;;
    {{ num('LR12',in0_d0) }}
group:
    SET LR4 CR0 ;;
row:
    SET LR14 LR2 ;;
{% if in0_d1 >= 4 %}
    {{ num('LR5',in0_d1//4) }}
full_pack:
    {{ pack('full',4) }}
    DEC LR5 1 ; BNE LR5 CR1 full_pack ;;
{% endif %}
{% if in0_d1%4 %}
    {{ pack('partial',in0_d1%4) }}
{% endif %}
    ADD LR4 LR4 {{ cr.arows }} ; BLT.S LR4 {{ cr.mk }} row ;;
    ADD LR2 LR2 {{ cr.rhs_pitch }} ; DEC LR12 1 ; BNE LR12 CR1 group ;;
    HALT ;;
{% else %}
{# Compute contiguous per-head tiles, then interleave the head tails into
   the required packed rows. The fast paired path avoids this round trip. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
    {{ num('LR2',start_b) }}
    {{ num('LR12',in0_d0) }}
generic_group:
    {{ num('LR4',m) }}
generic_row:
    SET LR14 LR2 ;;
    {{ num('LR5',in0_d1) }}
generic_head:
    SET LR10 LR14 ;;
    {{ num('LR9',(n+127)//128) }}
generic_tile:
    SET LR6 LR10 ;;
    {{ head('generic',0,true,false) }}
    DEC LR9 1 ; BEQ LR9 CR1 generic_last ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.clean }} LR3 ; INC LR3 1 ; INC LR10 1 ; B generic_tile ;;
generic_last:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.clean }} LR3 ; INC LR3 1 ; ADD LR1 LR1 {{ cr.arows }} ; ADD LR14 LR14 {{ cr.head_b }} ;;
    DEC LR5 1 ; BNE LR5 CR1 generic_head ;;
    DEC LR4 1 ; BNE LR4 CR1 generic_row ;;
    ADD LR2 LR2 {{ cr.rhs_pitch }} ; DEC LR12 1 ; BNE LR12 CR1 generic_group ;;

{# LR1 walks temporary head tiles, LR3 walks output rows. All bytes of
   LRD10 name the same destination, independent of pair byte order. #}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    DEC LR3 1 ; INC LR2 127 ;;
    {{ num('LR12',in0_d0*m) }}
{% macro repack(tag, heads) %}
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    {{ num('LR5',heads) }}
{{ tag }}_head:
    {{ num('LR6',n) }}
{{ tag }}_tile:
    SET LR7 CR0 ; LD.MULT R0 LR1 {{ cr.clean }} ;;
{{ tag }}_lane:
    MULT.EE LR7 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD10 LRD10 7 ; DEC LR6 1 ; BEQ LR9 LR2 {{ tag }}_flush ;;
    INC LR9 1 ; ADDBI LRD10 1 ; B {{ tag }}_step ;;
{{ tag }}_flush:
    {{ store('L') }} INC LR3 1 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; SET LR11 CR0 ;;
{{ tag }}_step:
    BEQ LR6 CR0 {{ tag }}_end_head ;;
    INC LR7 1 ; BNE LR7 LR2 {{ tag }}_lane ;;
    INC LR1 1 ; B {{ tag }}_tile ;;
{{ tag }}_end_head:
    INC LR1 1 ; DEC LR5 1 ; BNE LR5 CR1 {{ tag }}_head ;;
    {% if heads*n%128 %}
    {{ store('L') }} INC LR3 1 ;;
    {% endif %}
    {% for _ in range((4*n+127)//128-(heads*n+127)//128) if n <= 128 %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; {{ store('L') }} INC LR3 1 ;;
    {% endfor %}
    {% if n > 128 and heads < 4 %}
    {{ num('LR6',(4*n+127)//128-(heads*n+127)//128) }}
{{ tag }}_pad:
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; {{ store('L') }} INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 {{ tag }}_pad ;;
    {% endif %}
{% endmacro %}
repack_row:
    {% if in0_d1 >= 4 %}
    {{ num('LR4',in0_d1//4) }}
repack_full:
    {{ repack('gfull',4) }}
    DEC LR4 1 ; BNE LR4 CR1 repack_full ;;
    {% endif %}
    {% if in0_d1%4 %}{{ repack('gpartial',in0_d1%4) }}{% endif %}
    DEC LR12 1 ; BNE LR12 CR1 repack_row ;;
    HALT ;;
{% endif %}
