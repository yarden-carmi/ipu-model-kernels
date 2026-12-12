{% set ip = [in0_d2, 128 // in0_d3] | min %}
{% set nt = (in0_d2 + ip - 1) // ip %}
{% set span = ip * in0_d3 %}
{% set p = 128 // out0_d1 %}
{% set groups = (out0_d3 + p - 1) // p %}
{% set end = (out0_d3 - 1) % p + 1 %}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qs = cr.scratch_q ~ '.L' %}
{% macro init(r, x) %}
    SET {{r}} CR0 ;;
{% if x %}    INC {{r}} {{x}} ;;
{% endif %}
{% endmacro %}
{% macro mac(s, first=false) %}MULT.RC.VE LR0 {{s}} 0 LR0 {{f}} {{qi}} ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro chunk(tag, count, last=false) %}
    INC LR4 1 ; LD.MULT R0 LR4 {{cr.w}} ; SET LR1 CR0 ;;
    INC LR4 1 ; LD.MULT R1 LR4 {{cr.w}} ; INC LR1 127 ;;
    SET LR2 LR1 ; SET LR1 CR0 ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
    INC LR10 {{count - 1}} ;;
{% if s0_k <= 128 and count > 1 %}
{% for j in range(1, (count + 1)//2, 32) %}
{% for i in range(j, [j + 32, (count + 1)//2] | min) %}
    {{mac('LR1')}} ; INC LR1 1 ; ADD LR3 LR3 {{cr.tiles}} ;;
    {{mac('LR2')}} ; INC LR2 2 ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
    {{mac('LR1')}} ; INC LR1 1 ; ADD LR3 LR3 {{cr.tiles}} ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
{% endfor %}
{% endfor %}
{% if count % 2 == 0 %}
    {{mac('LR1')}} ; INC LR1 1 ; ADD LR3 LR3 {{cr.tiles}} ;;
    {{mac('LR2')}} ; INC LR2 2 ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
    {{mac('LR1')}} ; INC LR1 1 ;;
{% else %}
    {{mac('LR1')}} ; INC LR1 1 ;;
    {{mac('LR2')}} ; INC LR2 1 ;;
{% endif %}
{% else %}
{% if count > 1 %}
{{tag}}_tap:
    {{mac('LR1')}} ; INC LR1 1 ; ADD LR3 LR3 {{cr.tiles}} ;;
    {{mac('LR2')}} ; INC LR2 1 ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ; DEC LR10 1 ; BNE LR10 CR1 {{tag}}_tap ;;
{% endif %}
    {{mac('LR1')}} ; INC LR1 1 {% if not last %}; ADD LR3 LR3 {{cr.tiles}}{% endif %} ;;
    {{mac('LR2')}} ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
{{init('LR12', in0_d0)}}
batch:
    SET LR7 CR0 ; SET LR5 CR0 ;;
{{init('LR8', s0_n)}}
channel:
    SET LR6 CR0 ;;
spatial:
    ADD LR3 LR14 LR6 ; SET LR4 LR7 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    {{mac('CR1',true)}} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    {{mac('CR1')}} ;;
{% if s0_k > 128 %}
{{init('LR9', (s0_k-1)//128)}}
chunk_loop:
{{chunk('full',128)}}
    DEC LR9 1 ; BNE LR9 CR1 chunk_loop ;;
{% endif %}
{{chunk('tail',(s0_k-1)%128+1,true)}}
    ACTIVATE.QUANTIZE identity {{f}} {{qs}} {{cr.plane}} LR5 ; INC LR6 1 ;;
    INC LR5 1 ; BLT.S LR6 {{cr.tiles}} spatial ;;
    ADD LR7 LR4 CR1 ; DEC LR8 1 ; BNE LR8 CR1 channel ;;

    SET LR10 CR0 ; SET LR11 CR0 ;;
{{init('LR6',span)}}
{{init('LR7',out0_d2 - 1)}}
height:
{{init('LR8',groups - 1)}}
group:
    SET LR4 CR0 ; SET LR9 CR0 ;;
    DEC LR4 1 ; INC LR9 {{end - 1}} ; BEQ LR8 CR0 pixel ;;
    INC LR9 {{[p,out0_d3]|min - end}} ;;
pixel:
    SET LR3 LR10 ; {% if s0_n > 32 %}SET LR5 CR0 ; {% endif %}LD.MULT R0 LR3 {{cr.plane}} ;;
{% if s0_n > 32 %}
    INC LR5 {{s0_n - 1}} ;;
{% endif %}
{% macro gather_one() %}MULT.EE LR11 CR1 0 LR0 {{f}} {{qs}} ; AGG.SUM.FIRST LR4 {{cr.scalar}}.L ; INC LR4 1 ; ADD LR3 LR3 {{cr.tiles}} ; LD.MULT R0 LR3 {{cr.plane}}{% endmacro %}
{% if 1 < s0_n <= 32 %}
{% for c in range(s0_n - 1) %}
    {{gather_one()}} ;;
{% endfor %}
{% elif s0_n > 32 %}
gather:
    {{gather_one()}} ; DEC LR5 1 ; BNE LR5 CR1 gather ;;
{% endif %}
    MULT.EE LR11 CR1 0 LR0 {{f}} {{qs}} ; AGG.SUM.FIRST LR4 {{cr.scalar}}.L ; INC LR4 1 ;;
    INC LR11 1 ;;
    BNE LR11 LR6 pixel_advance ;;
    SET LR11 CR0 ; INC LR10 1 ;;
pixel_advance:
    DEC LR9 1 ; BNE LR9 CR0 pixel ;;
    LD.MULT R0 LR15 {{cr.in1}} ; BEQ LR8 CR0 store_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.store}}.L {{cr.qf_out0}}.L {{cr.out0}} LR15 ; DEC LR8 1 ;;
    INC LR15 1 ; B group ;;
store_tail:
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR15 ; DEC LR7 1 ;;
    INC LR15 1 ; BLT.S LR7 CR0 batch_end ;;
    B height ;;
batch_end:
    ADD LR14 LR14 LR13 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
