{# Stream aligned keys directly; retain the feature-major fallback for
   reductions whose queries cannot use aligned cyclic windows. #}
{% set ap = 128 if in0_d2%128 and in0_d1>1 else 1 %}
{% set ar = ((in0_d1+ap-1)//ap)*((ap*in0_d2+127)//128) %}
{% set aligned = k%16 == 0 and 128%k == 0 and in1_d3 == k %}
{% set bp = 1 if aligned else 9 %}
{% set br = (bp*in1_d3+127)//128 %}
{% set bh = ((in1_d2+bp-1)//bp)*br %}
{% set ah = out0_d1*m*k %}
{% set heads = out0_d1 %}
{% set op = [4,128//n]|min if aligned and n%16 == 0 and 128%n == 0 else 1 %}
{% macro move(reg, amount) %}
{% set value = amount|abs %}
{% if value > 255 %}
    SET LR14 CR0 ;;
    {% for bit in range(32)|reverse %}
    {% if value // (2**bit) %}
    ADD LR14 LR14 LR14 ;;
    {% if value // (2**bit) % 2 %} INC LR14 1 ;; {% endif %}
    {% endif %}
    {% endfor %}
    {{ 'ADD' if amount > 0 else 'SUB' }} {{ reg }} {{ reg }} LR14 ;
{% elif value %}{{ 'INC' if amount > 0 else 'DEC' }} {{ reg }} {{ value }} ;{% endif %}
{% endmacro %}
{% macro advance(ptr, lane, tag, step) %}
{% if step//128 %}{{ move(ptr,step//128) }} ;;{% endif %}
{% if step%128 %}
    INC {{ lane }} {{ step%128 }} ;;
    BLT.S {{ lane }} LR15 {{ tag }} ;;
    DEC {{ lane }} 128 ; INC {{ ptr }} 1 ;;
{{ tag }}:
{% endif %}
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0|default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
{% macro mac(first=false) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
{% macro packed_dots(count, ahead, tag) %}
    {% for i in range(count) %}
    MULT.RC.VV LR{{ 8+i }} R0 0 LR0 {{ cr.unit }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.unit }}.H ;
    {% if i == 0 %}{{ move('LR13',1-(count-1)*n) }}{% else %}INC LR13 {{ n }} ;{% endif %}
    {% if i == count-1 and ahead %}INC LR12 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ; BLT.S LR12 LR14 {{ tag }}_columns ;{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro packed_group(count, tag, half) %}
{{ tag }}:
    {% if count*k%128 == 0 and m*k%128 == 0 %}
    {# Whole-row groups can share one cyclic slot between adjacent queries. #}
    {% for i in range(count) %}
    {% set slot = i*k//128 %}
    {% if i*k%128 == 0 %}
    {% if slot == 0 %}SET LR{{ 8+i }} CR0 ;;
    {% else %}ADD LR{{ 8+i }} LR{{ 8+i-128//k }} LR15 ;;{% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR{{ 8+i }} ;;
    INC LR1 1 ;;
    {% else %}
    SET LR{{ 8+i }} LR{{ 8+i-1 }} ;;
    INC LR{{ 8+i }} {{ k }} ;;
    {% endif %}
    {% endfor %}
    {% else %}
    {% for i in range(count) %}
    SET LR{{ 8+i }} CR0 ;;
    {% if i %}{{ move('LR' ~ (8+i),128*i) }} ;;{% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR{{ 8+i }} ;;
    ADD LR{{ 8+i }} LR{{ 8+i }} LR2 ;;
    {{ advance('LR1','LR2',tag ~ '_query_' ~ i,k) }}
    {% endfor %}
    {% endif %}
    SET LR12 LR3 ; SET LR13 CR0 ; SET LR14 LR3 ;;
    INC LR14 {{ n-2 }} ; LD.MULT R0 LR12 {{ cr.in1 }} ; {{ move('LR13',(count-1)*n-1) }} ;;
{{ tag }}_columns:
    {{ packed_dots(count,true,tag) }}
    {{ packed_dots(count,false,tag) }}
    INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0|default('identity') }} {{ cr.aux }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 {{ cr.b }} ;;
    SET LR15 CR0 ; DEC LR4 1 ;;
    INC LR15 128 ;;
batch:
    SET LR5 CR0 ;;
    {{ move('LR5',heads) }} ;;
head:
{% if op > 1 %}
    SET LR7 {{ cr.m }} ;;
    {% if m >= op %}
    {{ packed_group(op,'packed_full','L') }}
    SET LR14 CR0 ; DEC LR7 {{ op }} ;;
    INC LR14 {{ op-1 }} ;;
    BLT.S LR14 LR7 packed_full ;;
    {% endif %}
    {% if m%op %}{{ packed_group(m%op,'packed_tail','H') }}{% endif %}
{% elif aligned %}
    SET LR7 {{ cr.m }} ; SET LR14 CR1 ;;
    INC LR14 1 ;;
dot_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR10 LR3 ; SET LR8 {{ cr.n }} ;;
    DEC LR10 1 ;;
dot_tile:
    SET LR12 LR8 ; SET LR13 CR0 ; BLT.S LR8 LR15 dot_setup ;;
    SET LR12 LR15 ;;
dot_setup:
    LD.MULT R0 LR10 {{ cr.in1 }} ; INC LR10 1 ; DEC LR13 1 ; BEQ LR12 CR1 dot_last ;;
dot_loop:
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.unit }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.unit }}.H ;
    LD.MULT R0 LR10 {{ cr.in1 }} ; INC LR10 1 ; INC LR13 1 ; DEC LR12 1 ; BNE LR12 LR14 dot_loop ;;
dot_last:
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.unit }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.unit }}.H ; INC LR13 1 ; BLT.S LR15 LR8 dot_more ;;
    {{ store('H') }}
    {{ advance('LR1','LR2','dot_next_query',k) }}
    DEC LR7 1 ; BNE LR7 CR1 dot_row ;;
    B head_done ;;
dot_more:
    {{ store('L') }}
    DEC LR8 128 ; B dot_tile ;;
{% else %}
    SET LR7 CR0 ; SET LR8 LR3 ; SET LR9 CR0 ;;
feature:
    SET LR10 LR8 ; SET LR11 LR7 ; SET LR12 {{ cr.n }} ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR14 9 ;;
gather:
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR13 {{ cr.unit }}.L ; DEC LR12 1 ; BEQ LR12 CR1 gather_tail ;;
    INC LR13 1 ; DEC LR14 1 ; BEQ LR14 CR1 next_group ;;
    {{ advance('LR10','LR11','next_column',in1_d3) }}
    B gather_continue ;;
gather_continue:
    BLT.S LR13 LR15 gather ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L {{ cr.query }} LR9 ; SET LR13 CR0 ;;
    INC LR9 1 ; B gather ;;
next_group:
    {{ move('LR10',br-(8*in1_d3)//128) }} SET LR14 CR0 ;;
    INC LR14 9 ;;
    {% if (8*in1_d3)%128 %}
    BGE.S LR11 LR7 group_carry ;;
    DEC LR10 1 ;;
group_carry:
    {% endif %}
    SET LR11 LR7 ; B gather_continue ;;
gather_tail:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.H {{ cr.qf_in1 }}.L {{ cr.query }} LR9 ;;
    INC LR9 1 ;;
    BEQ LR9 {{ cr.aux }} keys_done ;;
    {{ advance('LR8','LR7','next_feature',1) }}
    B feature ;;
keys_done:
    SET LR7 {{ cr.m }} ;;
row:
    SET LR9 CR0 ; SET LR10 CR0 ;;
tile:
    SET LR11 LR1 ; SET LR13 LR2 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; DEC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.query }} LR0 ; INC LR10 1 ; BEQ LR12 CR1 single ;;
    {{ mac(true) }} LD.MULT.CYCLIC LR10 {{ cr.query }} LR0 ; INC LR10 1 ; DEC LR12 1 ; B advance_query ;;
reduce:
    {{ mac() }} LD.MULT.CYCLIC LR10 {{ cr.query }} LR0 ; INC LR10 1 ; DEC LR12 1 ;;
advance_query:
    INC.MODP2 LR13 CR1 7 ;;
    BNE LR13 CR0 query_ready ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 1 ;;
query_ready:
    BNE LR12 CR1 reduce ;;
    {{ mac() }} B tile_done ;;
single:
    {{ mac(true) }} ;;
tile_done:
    INC LR9 128 ;;
    BLT.S LR9 {{ cr.n }} more_tiles ;;
    {{ store('H') }}
    {{ advance('LR1','LR2','next_query',k) }}
    DEC LR7 1 ; BNE LR7 CR1 row ;;
    B head_done ;;
more_tiles:
    {{ store('L') }}
    B tile ;;
{% endif %}
head_done:
    DEC LR6 1 ; BEQ LR6 CR1 done ;;
    {{ move('LR3',bh) }} DEC LR5 1 ; BNE LR5 CR1 head ;;
    {{ move('LR1',(ar if in0_d0>1 else 0)-ah//128) }} SET LR2 CR0 ;;
    {{ move('LR3',((in1_d1 if in1_d0>1 else 0)-heads)*bh) }} B batch ;;
done:
    HALT ;;
