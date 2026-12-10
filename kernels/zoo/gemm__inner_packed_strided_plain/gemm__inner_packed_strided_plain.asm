{% set f = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set one = cr.workfmt ~ '.H' %}
{% set q = cr.workfmt ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set tiles = (s0_n + 127) // 128 %}
{% set d = in0_d3 %}
{% set groups = (s0_k + d - 1) // d %}

{% macro ve(src='CR1', op='ADD', fmt=q) -%}
MULT.VE LR0 {{ src }} 0 LR0 {{ f }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro save(ptr, ds=f, fn='identity') -%}
ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }}
{%- endmacro %}
{% macro encode(ptr, count, ds=f) %}
    {{ save(ptr,ds) }} ;;
    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
{% for i in range(count-1) %}
    {{ ve(op='SUB') }} ; INC {{ ptr }} 1 ; {{ save(ptr,ds) }} ;;
{% if not loop.last %}    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro tap(scalar, first=false, more=true, advance=false, packed=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ 'LR14' if packed and loop.last else scalar }} 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if first and loop.first %}.FIRST{% endif %}{% if not loop.last or more %} ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1{% endif %}{% if packed and loop.last %} ; SET LR14 LR9 ; INC LR9 1{% endif %} ;;
{% endfor %}
{% if advance and not packed %}    INC LR9 1 ;;{% endif %}
{% endmacro %}
{% macro lut() %}
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 LR14{% if not loop.first %} ; INC LR14 1{% endif %} ;;
{% endfor %}
{% endmacro %}
    {{ lut() }}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR11 {{ cr.group_end }}.L ; SET LR12 {{ cr.group_end }}.H ; SET LR13 CR0 ;;
{% if tiles > 1 %}    INC LR13 {{ tiles-1 }} ;;{% endif %}
row:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR15 CR0 ;;
    INC LR15 16 ; DEC LR6 1 ;;
tile:
    SET LR7 LR2 ; SET LR8 LR3 ; SET LR9 LR4 ;; SET LR10 LR12 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    {{ tap('CR1',true) }}
group:
    LD.MULT R0 LR7 {{ cr.in0 }} ; DEC LR10 1 ;;
{% if s0_k % d %}
    BEQ LR10 CR0 partial_group ;;
{% endif %}
{% if d <= 32 %}
{% for i in range(d) %}
    {{ tap('LR9',more=not loop.last or s0_k % d != 0,packed=true) }}
{% endfor %}
{% else %}
    SET LR14 LR9 ;;
{% if d > 1 %}
    INC LR14 {{ d-1 }} ;;
lane:
    {{ tap('LR9',advance=true) }}
    BLT.S LR9 LR14 lane ;;
{% endif %}
    {{ tap('LR9',more=s0_k % d != 0,advance=true) }}
{% endif %}
{% if s0_k % d %}
    B group_end ;;
partial_group:
{% if s0_k % d > 1 %}
    SET LR14 LR9 ;; INC LR14 {{ s0_k % d - 1 }} ;;
partial_lane:
    {{ tap('LR9',advance=true) }}
    BLT.S LR9 LR14 partial_lane ;;
{% endif %}
    {{ tap('LR9',more=false,advance=true) }}
    B gemm_done ;;
{% endif %}
group_end:
    INC LR8 1 ; SET LR14 CR0 ;;
    INC LR14 {{ 2*d }} ;;
    BEQ LR8 LR11 next_head ;;
    BNE LR9 LR14 group_ready ;;
    B next_pack ;;
next_head:
    SET LR8 CR0 ;;
next_pack:
    INC LR7 1 ; SET LR9 CR0 ;;
group_ready:
{% if s0_k % d == 0 %}
    BEQ LR10 CR0 gemm_done ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% endif %}
    B group ;;
gemm_done:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {{ ve(fmt=cr.qf_in1 ~ '.L') }} ; INC LR1 1 ;;
{% if tiles > 1 %}
    BEQ LR5 LR13 final_tile ;;
    {{ encode('LR15',3) }}
    INC LR15 1 ; INC LR5 1 ; B tile ;;
{% endif %}
final_tile:
    {{ encode('LR15',3,tail) }}
    SET LR2 LR7 ; SET LR3 LR8 ; SET LR4 LR9 ;;

{# Statistics and affine operate on one token's three-piece tiles. #}
{% macro begin() %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 16 ; INC LR7 128 ;;
{% endmacro %}
{% macro scan(name, body) %}
    {{ begin() }}
{{ name }}_loop:
{% if tiles > 1 %}
    BEQ LR5 LR13 {{ name }}_tail ;;
    {{ body(f) }}
    INC LR5 1 ; B {{ name }}_loop ;;
{% endif %}
{{ name }}_tail:
    {{ body(tail) }}
{% endmacro %}
{% macro sumtile(ds) %}
{% for i in range(3) %}
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
{% macro average() %}
    SET LR8 CR0 ;;
    {{ encode('LR8',3,one) }}
    SET LR8 CR0 ; SET LR9 CR0 ;;
{% for j in range(3) %}
    LD.MULT.CYCLIC LR9 {{ cr.stats }} LR0 ; SET LR8 CR0 ;;
{% for i in range(3) %}
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i==0 and j==0 %}.FIRST{% endif %} ; INC LR8 1{% if loop.last %} ; INC LR9 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    {{ ve('CR0','ADD.FIRST') }} ;;
    {{ scan('sum',sumtile) }}
    {{ average() }}
    SET LR8 CR0 ;; INC LR8 3 ;;
    {{ encode('LR8',3,one) }}
{% macro center(ds) %}
{% for i in range(3) %}
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    {{ ve(op='ADD.FIRST' if loop.first else 'ADD') }}{% if not loop.last %} ; INC LR6 1{% endif %} ;;
{% endfor %}
    SET LR8 CR0 ; DEC LR6 2 ;; INC LR8 3 ;;
{% for i in range(3) %}
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; INC LR8 1 ;;
{% endfor %}
    {{ encode('LR6',3,ds) }}
    INC LR6 1 ;;
{% endmacro %}
    {{ scan('center',center) }}
{% macro vartile(ds) %}
    SET LR8 LR6 ;;
{% for i in range(3) %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; SET LR9 LR8 ;;
{% for j in range(3) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; INC LR9 1{% if loop.last %} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    {{ ve('CR0','ADD.FIRST') }} ;;
    {{ scan('var',vartile) }}
    {{ average() }}
    SET LR8 CR0 ; SET LR9 CR0 ;; INC LR9 3 ; INC LR8 6 ;;
    LD.MULT R0 LR9 {{ cr.stats }} ;;
    {{ ve() }} ; {{ save('LR8',f,'rsqrt') }} ;;
    INC LR8 1 ;;
    {{ encode('LR8',2) }}
{# Refine the rounded rsqrt using y * (3 - variance*y*y) / 2. #}
    SET LR8 CR0 ;; INC LR8 6 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 3 ;;
    {{ encode('LR8',2) }}
    SET LR9 CR0 ;; INC LR9 4 ;; LD.MULT R0 LR9 {{ cr.stats }} ;;
    {{ ve(op='ADD.FIRST') }} ;;
    {{ ve() }} ; SET LR8 CR0 ;; INC LR8 7 ;;
{% for i in range(2) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ; SET LR9 CR0 ;; INC LR9 9 ; INC LR8 1 ;;
{% for j in range(2) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; INC LR9 1 ;;
{% endfor %}
{% endfor %}
    SET LR8 CR0 ;; INC LR8 11 ;;
    {{ encode('LR8',2) }}
    SET LR8 CR0 ; SET LR9 CR0 ;; INC LR8 6 ; INC LR9 5 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;; LD.MULT R0 LR9 {{ cr.stats }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 7 ; {{ save('LR8') }} ;;
    SET LR8 CR0 ;; INC LR8 13 ;; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;; DEC LR8 2 ;;
{% for i in range(2) %}
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR8 1 ;;
{% endfor %}
    INC LR8 1 ;;
    {{ encode('LR8',2) }}
    SUB LR14 LR1 LR13 ; SET LR10 CR0 ;;
    DEC LR14 1 ;;

{% macro affine(ds) %}
    SET LR8 CR0 ;; INC LR8 14 ;;
{% for i in range(2) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ; SET LR9 LR10 ;;
{% if not loop.first %}DEC LR9 3 ;;{% endif %}
{% for j in range(3) %}
    LD.MULT R0 LR9 {{ cr.affine }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i==0 and j==0 %}.FIRST{% endif %} ; INC LR9 1{% if loop.last %} ; INC LR8 1{% endif %} ;;
{% endfor %}
{% if loop.first %}SET LR10 LR9 ;;{% endif %}
{% endfor %}
    SET LR8 CR0 ;; INC LR8 11 ;;
    {{ encode('LR8',2) }}
    DEC LR8 2 ; SET LR9 LR6 ;;
{% for i in range(2) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ; SET LR9 LR6 ;;
{% for j in range(3) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i==0 and j==0 %}.FIRST{% endif %} ; INC LR9 1{% if loop.last %} ; INC LR8 1{% endif %} ;;
{% endfor %}
{% endfor %}
    SET LR6 LR9 ;;
{% for i in range(3) %}
    LD.MULT R0 LR10 {{ cr.affine }} ;;
    {{ ve() }} ; INC LR10 1{% if loop.last %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14{% endif %} ;;
{% endfor %}
    INC LR14 1 ;;
{% endmacro %}
    {{ scan('affine',affine) }}
    BLT.S LR1 {{ cr.output_rows }} row ;;
    HALT ;;
