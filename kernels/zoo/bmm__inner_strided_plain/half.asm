{% set a = (in0_d2 + 127)//128 %}
{% set d = (in1_d2 + 127)//128 %}
{% set tiles = (n+127)//128 %}
{% set full = cr.bits6full ~ '.H' %}
{% set half = cr.bits6full ~ '.L' %}
{% macro bump(reg, value, tmp='LR10') %}
{% if 0 < value < 256 %}
    INC {{ reg }} {{ value }} ;;
{% elif -256 < value < 0 %}
    DEC {{ reg }} {{ -value }} ;;
{% elif value %}
    SET {{ tmp }} CR0 ;;
{% for i in range(16,-1,-1) %}
{% if (value|abs)//(4**i) %}
{% if (value|abs)//(4**(i+1)) %}
    ADD {{ tmp }} {{ tmp }} {{ tmp }} ;;
    ADD {{ tmp }} {{ tmp }} {{ tmp }} ;;
{% endif %}
{% set digit = (value|abs)//(4**i)%4 %}
{% if digit %} INC {{ tmp }} {{ digit }} ;; {% endif %}
{% endif %}
{% endfor %}
    {{ 'ADD' if value > 0 else 'SUB' }} {{ reg }} {{ reg }} {{ tmp }} ;;
{% endif %}
{% endmacro %}
{% macro pack(tag, base, qf, src, stride, start, count) %}
    SET LR6 {{ src }} ; SET LR7 CR0 ; SET LR8 CR0 ;;
    {{ bump('LR7',start) }}
    {{ bump('LR8',count) }}
    LD.MULT R0 LR6 {{ base }} ;;
pack_{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qf }} ; ACC.STRIDE 64 off on_inv LR0 ;
    ACTIVATE.QUANTIZE identity {{ half }} {{ qf }} {{ cr.masks }} LR7 ;
    DEC LR8 1 ; BEQ LR8 CR1 packed_{{ tag }} ;;
    INC LR7 1 ; ADD LR6 LR6 {{ stride }} ; LD.MULT R0 LR6 {{ base }} ; B pack_{{ tag }} ;;
packed_{{ tag }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR13 CR0 ;;
    {{ bump('LR14',b*m*tiles) }}
    {{ bump('LR15',a) }}
    {{ bump('LR13',d) }}
head:
    BEQ LR3 CR0 low_begin ;;
    {{ pack('a',cr.in0,cr.qf_in0~'.L','LR1','LR15',0,m) }}
    {{ pack('b',cr.in1,cr.qf_in1~'.L','LR2','LR13',m,n) }}
    B high_begin ;;

{% macro rows(tag, high) %}
{% set abase = cr.masks if high else cr.in0 %}
{% set bbase = cr.masks if high else cr.in1 %}
{% set stride = 'CR1' if high else 'LR13' %}
{% set step = 1 if high else d %}
{{ tag }}_begin:
    SET LR6 {{ 'CR0' if high else 'LR1' }} ; SET LR8 CR0 ;;
    {{ bump('LR8',m) }}
{{ tag }}_query:
    SET LR7 {{ 'CR0' if high else 'LR2' }} ; LD.MULT.CYCLIC LR6 {{ abase }} LR0 ;;
    {% if high %}{{ bump('LR7',m) }}{% endif %}
{{ tag }}_tile:
    SET LR9 LR7 ; SET LR11 CR0 ; SET LR12 {{ cr.n }} ;;
    DEC LR11 1 ;;
{% if tiles > 1 %}
    SET LR10 {{ 'CR0' if high else 'LR2' }} ;;
    {{ bump('LR10',(m if high else 0)+(tiles-1)*128*step,'LR12') }}
    BGE.S LR7 LR10 {{ tag }}_tail_count ;;
    SET LR12 CR0 ;;
    INC LR12 126 ; B {{ tag }}_load ;;
{{ tag }}_tail_count:
    SET LR12 {{ cr.n }} ;;
{% endif %}
    {{ bump('LR12',-(tiles-1)*128-2) }}
{{ tag }}_load:
    LD.MULT R0 LR9 {{ bbase }} ; DEC LR12 1 ; BGE.S LR11 LR12 {{ tag }}_last ;;
{{ tag }}_dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ half }} ;
    INC LR11 1 ; ADD LR9 LR9 {{ stride }} ; LD.MULT R0 LR9 {{ bbase }} ; BLT.S LR11 LR12 {{ tag }}_dot ;;
{{ tag }}_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ half }} ; INC LR11 1 ;;
{% if tiles > 1 %}
    SET LR10 {{ 'CR0' if high else 'LR2' }} ;;
    {{ bump('LR10',(m if high else 0)+(tiles-1)*128*step,'LR12') }}
    BGE.S LR7 LR10 {{ tag }}_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    {{ bump('LR7',128*step) }}
    B {{ tag }}_tile ;;
{{ tag }}_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask_format }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; DEC LR8 1 ; ADD LR6 LR6 {{ 'CR1' if high else 'LR15' }} ; BNE LR8 CR1 {{ tag }}_query ;;
    B head_done ;;
{% endmacro %}
    {{ rows('low',false) }}
    {{ rows('high',true) }}
head_done:
    BEQ LR4 LR14 done ;;
    INC LR5 1 ; SET LR12 CR0 ;;
    {{ bump('LR12',out0_d1) }}
    BEQ LR5 LR12 next_group ;;
    BEQ LR3 CR0 upper ;;
    SET LR3 CR0 ; INC LR1 1 ; INC LR2 1 ; B head ;;
upper:
    SET LR3 CR1 ; B head ;;
next_group:
    {{ bump('LR1',(in0_d1*a if in0_d0 > 1 else 0)-(out0_d1-1)//2) }}
    {{ bump('LR2',(in1_d1*d if in1_d0 > 1 else 0)-(out0_d1-1)//2) }}
    SET LR3 CR0 ; SET LR5 CR0 ; B head ;;
done:
    HALT ;;
