{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.work ~ '.L' %}
{% set g = q %}
{% set f = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set tiles = (s0_n+127)//128 %}
{% macro lut(base) %}
    SET LR5 CR0 ;; DEC LR5 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{base}} LR5 ; INC LR5 1 ;;
{% endfor %}
{% endmacro %}
{% macro put(reg,fmt=q,ds=f,fn='identity',base=cr.tmp) -%}
ACTIVATE.QUANTIZE {{fn}} {{ds}} {{fmt}} {{base}} {{reg}}
{%- endmacro %}
{% macro vec(op,fmt=q) -%}
MULT.VE LR0 CR1 0 LR0 {{f}} {{fmt}} ; ACC.{{op}}
{%- endmacro %}
{% macro ee(op,scalar='CR1') -%}
MULT.EE LR0 {{scalar}} 0 LR0 {{f}} {{q}} ; ACC.{{op}}
{%- endmacro %}
{% macro rc(op,slot='LR0',scalar='LR0') -%}
MULT.RC.VE {{slot}} {{scalar}} 0 LR0 {{f}} {{q}} ; ACC.{{op}}
{%- endmacro %}
{% macro dot(tag,count) %}
    SET LR7 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    INC LR1 1 ;;
{% if count > 8 %}
{% if count != 128 %}
    SET LR8 CR0 ;; INC LR8 {{count-1}} ;;
{% endif %}
dot_{{tag}}:
    {{tap(' ; INC LR7 1 ; BLT.S LR7 LR8 dot_' ~ tag)}}
{% else %}
{% for i in range(count) %}
    {{tap('' if loop.last else ' ; INC LR7 1')}}
{% endfor %}
{% endif %}
{% endmacro %}
{% macro tap(control) %}
{% for i in range(3) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{f}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1{% if loop.last %}{{control}}{% endif %} ;;
{% endfor %}
{% endmacro %}
{# Save a quantized part and its residual. LR5 advances to the residual. #}
{% macro split(ds=f) %}
    {{put('LR5',ds=ds)}} ;;
    LD.MULT R0 LR5 {{cr.tmp}} ;;
    {{vec('SUB')}} ; INC LR5 1 ; {{put('LR5',ds=ds)}} ;;
{% endmacro %}
{% macro average() %}
    SET LR5 CR0 ;;
    {{split(one)}}
    SET LR6 CR0 ;; INC LR6 3 ;;
{% for i in range(3) %}
    LD.MULT.CYCLIC LR6 {{cr.norm}} LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ; INC LR6 1 ;;
    {{rc('ADD.FIRST' if loop.first else 'ADD')}} ; LD.MULT R0 LR5 {{cr.tmp}} ;;
    {{rc('ADD')}} ;;
{% endfor %}
{% endmacro %}
{% macro gelu(ds) %}
    {# GELU(x) = relu(x) + GELU(-abs(x)); the negative lobe needs a much smaller output scale. #}
    SET LR5 CR0 ;; INC LR5 8 ; {{put('LR5',q,ds,'relu')}} ;;
    LD.MULT R0 LR5 {{cr.tmp}} ;;
    {{vec('SUB')}} ;;
    MULT.VE LR0 {{cr.sample_scale}} 0 LR0 {{f}} {{q}} ; ACC.ADD ; INC LR5 1 ; {{put('LR5',q,ds,'relu')}} ;;
    LD.MULT R1 LR5 {{cr.tmp}} ;;
    {{vec('SUB')}} ;;
    MULT.VE LR0 {{cr.sample_scale}} 0 LR0 {{f}} {{q}} ; ACC.ADD ;;
    MULT.VE LR10 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ;;
    MULT.VE LR10 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{iq}} ; ACC.MAX ;;
    SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{6+6*tiles}} ; LD.MULT R0 LR11 {{cr.norm}} ;;
    {{vec('ADD')}} ; {{put('LR5',q,ds,'generic')}} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.norm}} ;;
{% for i in range(7) %}
    {{vec('ADD')}} ; INC LR5 1 ; {{put('LR5',q,ds,'generic')}} ;;
{% endfor %}
    SET LR5 CR0 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
{% for i in range(8) %}
    MULT.VE LR0 {{cr.sample_scale}} 0 LR0 {{f}} {{q}} ; ACC.{{'ADD.FIRST' if loop.first else 'ADD'}}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}}{% endif %} ;;
{% endfor %}
    SET LR5 CR0 ;; INC LR5 8 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
    {{vec('ADD')}} ;;
    MULT.VE LR0 {{cr.sample_scale}} 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
    {{vec('ADD')}} ;;
    {{put('LR3',g,ds)}} ;;
    LD.MULT R0 LR3 {{cr.tmp}} ; SET LR5 LR3 ;;
    {{vec('SUB')}} ; INC LR5 {{tiles}} ; {{put('LR5',g,ds)}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;; SET LR15 CR0 ; SET LR10 CR0 ;; INC LR10 128 ;;
row:
    {{lut(cr.lut)}}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;; SET LR9 CR0 ;;
    INC LR3 16 ; INC LR9 {{tiles}} ;;
tile:
    SET LR1 LR13 ; LD.MULT R0 LR2 {{cr.w}} ; SET LR8 CR0 ;;
    {{vec('ADD.FIRST',iq)}} ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ; INC LR8 127 ;;
{% for i in range(2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
{% endfor %}
{% for i in range(s0_k//128) %}
    {{dot('full_' ~ i,128)}}
{% endfor %}
{% if s0_k%128 %}{{dot('tail',s0_k%128)}}{% endif %}
    INC LR4 1 ;;
{% if s0_n%128 %}
    BEQ LR4 LR9 store_tail ;;
{% endif %}
    {{gelu(f)}}
    INC LR3 1 ; INC LR2 1 ; BLT.S LR4 LR9 tile ;;
{% if s0_n%128 %}
    B norm ;;
store_tail:
    {{gelu(tail)}}
{% endif %}
norm:
    SET LR3 CR0 ;; INC LR3 16 ;;
    SET LR4 CR0 ; MULT.EE LR0 CR0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ;;
mean:
    LD.MULT R0 LR3 {{cr.tmp}} ;;
    SET LR5 LR3 ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{g}} ; AGG.SUM LR0 {{f}} ; INC LR5 {{tiles}} ; LD.MULT R0 LR5 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{g}} ; AGG.SUM LR0 {{f}} ; INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR4 LR9 mean ;;
    {{average()}}
    SET LR5 CR0 ;; INC LR5 2 ;;
    {{split()}}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    INC LR3 16 ; INC LR7 {{16+2*tiles}} ;;
center:
    LD.MULT R0 LR3 {{cr.tmp}} ; SET LR5 LR3 ;;
    {{vec('ADD.FIRST',g)}} ; INC LR5 {{tiles}} ; LD.MULT R0 LR5 {{cr.tmp}} ;;
    {{vec('ADD',g)}} ; SET LR5 CR0 ;;
    INC LR5 2 ;;
{% for i in range(2) %}
    LD.MULT R0 LR5 {{cr.tmp}} ;;
    {{vec('SUB')}} ; INC LR5 1 ;;
{% endfor %}
    SET LR5 LR7 ; INC LR3 1 ; INC LR4 1 ;;
    {{split()}}
    INC LR7 2 ; BLT.S LR4 LR9 center ;;
    SET LR7 CR0 ; SET LR4 CR0 ; MULT.EE LR0 CR0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ;;
    INC LR7 {{16+2*tiles}} ;;
    SET LR10 CR0 ;; INC LR10 128 ;;
variance:
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR10 ;;
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ;;
{% for i in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ;;
{% endfor %}
    MULT.RC.VS LR10 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ; INC LR7 1 ; INC LR4 1 ;;
    BLT.S LR4 LR9 variance ;;
    {{average()}}
    SET LR6 CR1 ; LD.MULT R0 LR6 {{cr.norm}} ;;
    {{vec('ADD')}} ; SET LR5 CR0 ;;
    {{lut(cr.lut_rsqrt)}}
    SET LR5 CR0 ;; INC LR5 4 ;;
    {{put('LR5',fn='rsqrt')}} ;;
    INC LR5 1 ;;
    {{split()}}
    {# Refine y with y * (1.5 - 0.5 * variance * y*y). #}
    SET LR5 CR0 ;; INC LR5 4 ;;
    LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ; INC LR5 3 ;;
    {{split()}}
    SET LR5 CR0 ; SET LR6 CR0 ;; INC LR5 5 ; INC LR6 7 ;;
    LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0 ;;
    INC LR5 1 ;;
    SET LR10 CR0 ;; INC LR10 128 ;;
    LD.MULT.CYCLIC LR5 {{cr.tmp}} LR10 ;;
{% for i in range(2) %}
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    {{rc('ADD.FIRST' if loop.first else 'ADD')}} ; INC LR6 1 ;;
    {{rc('ADD','LR10')}} ;;
{% endfor %}
    {{split()}}
    SET LR6 CR0 ;; INC LR6 2 ; LD.MULT R0 LR6 {{cr.norm}} ;;
    {{vec('ADD.FIRST')}} ; DEC LR5 1 ;;
{% for i in range(2) %}
    LD.MULT R0 LR5 {{cr.tmp}} ;;
    {{ee('SUB',cr.half)}} ; INC LR5 1 ;;
{% endfor %}
    SET LR5 CR0 ;; INC LR5 11 ;;
    {{split()}}
    SET LR6 CR0 ;; INC LR6 4 ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR0 ; DEC LR5 1 ;;
{% for i in range(2) %}
    LD.MULT R0 LR5 {{cr.tmp}} ;;
    {{rc('ADD.FIRST' if loop.first else 'ADD')}} ; INC LR5 1 ;;
{% endfor %}
    {{split()}}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;; SET LR6 CR0 ;;
    INC LR7 {{16+2*tiles}} ; INC LR6 6 ;;
    LD.MULT R1 LR5 {{cr.tmp}} ;;
    DEC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
affine:
{% for i in range(3) %}
    LD.MULT.CYCLIC LR6 {{cr.norm}} LR0 ;;
    {{rc('ADD.FIRST' if loop.first else 'ADD')}} ; INC LR6 1 ;;
    {{rc('ADD','LR0','LR10')}} ;;
{% endfor %}
    SET LR5 CR0 ;; INC LR5 2 ;;
    {{split()}}
    LD.MULT.CYCLIC LR5 {{cr.tmp}} LR10 ;;
    DEC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0 ;;
{% for i in range(2) %}
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; ACC.{{'ADD.FIRST' if loop.first else 'ADD'}} ; INC LR7 1 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{f}} {{q}} ; ACC.ADD ;;
{% endfor %}
{% for i in range(3) %}
    LD.MULT R0 LR6 {{cr.norm}} ;;
    {{vec('ADD')}} ; INC LR6 1 ;;
{% endfor %}
    INC LR4 1 ;;
{% if s0_n%128 %}
    BEQ LR4 LR9 affine_tail ;;
{% endif %}
    {{put('LR14',cr.qf_out0 ~ '.L',fn=act_out0|default('identity'),base=cr.out0)}} ;;
{% if s0_n%128 %}
    B affine_next ;;
affine_tail:
    {{put('LR14',cr.qf_out0 ~ '.L',tail,act_out0|default('identity'),cr.out0)}} ;;
affine_next:
{% endif %}
    SET LR5 CR0 ; INC LR14 1 ;; INC LR5 14 ; LD.MULT R1 LR5 {{cr.tmp}} ;;
    DEC LR5 1 ;;
    LD.MULT R0 LR5 {{cr.tmp}} ; BLT.S LR4 LR9 affine ;;
    SET LR13 LR1 ; INC LR15 1 ;;
    BLT.S LR15 LR12 row ;;
    HALT ;;
