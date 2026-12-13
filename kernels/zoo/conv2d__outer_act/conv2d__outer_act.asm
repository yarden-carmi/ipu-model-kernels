{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.store_ds ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set pair = cin <= 64 and kh*kw <= 9 %}
{% set gather = cin <= 3 and kh*kw > 9 %}
{% set broadcast_interior = gather and in0_d2 >= kh and in0_d3 >= kw %}
{% set gy = 32 // kw %}
{% set grow = (kh + gy - 1) // gy %}
{% set digits = 2 if stride == 2 and cin <= 64 and not pair else 1 %}
{% set slots = ['LR0','LR10','LR11','LR12'] %}
{% set fast = pair and kh == 3 and kw == 3 and padding == 1 and in0_d2 >= 3 and in0_d3 >= 3 %}
{% set order = [0,3,1,4,2,5,7,8,6] if kh == 3 and kw == 3 else range(kh*kw) %}
{% macro off(r,n) %}
{% for j in range(0,n|abs,255) %}{{ 'INC' if n > 0 else 'DEC' }} {{r}} {{[255,n|abs-j]|min}} ;;{% endfor %}
{% endmacro %}
{% macro broadcast_mac(next_pixel=false, edge=false) %}
    LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ;;
{% for i in range(cin*digits) %}
    MULT.RC.VE LR0 {{['LR0','LR10','LR11'][i//digits]}} 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR6 1 {% if not loop.last %}; LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 {% elif next_pixel %}; INC LR15 1 ; LD.MULT R0 LR15 {{cr.in0}} {% elif edge %}; B broadcast_next {% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro load(t, b, tag, dst, shifted=false, gather_ra=false, interior=false) %}
{% set y = t // kw %}{% set x = t % kw %}
{% set yl = not interior and y < padding %}{% set xl = not interior and x < padding %}
{% set yh = not interior and (out0_d2-1)*stride-padding+y >= in0_d2 %}
{% set xh = not interior and (out0_d3-1)*stride-padding+x >= in0_d3 %}
{% set direct = not (yl or yh or xl or xh or b or t or shifted == 2) %}
{% set delta = (y*in0_d3+x)*ib+b %}
{% set pitch_step = delta > 255 and y > 0 and shifted != 2 %}
{% if not direct %}
    {% if pitch_step %}ADD LR15 LR5 {{cr.input_steps}}.L{% else %}SET LR15 LR5{% endif %} {% if yl or yh %}; SET LR13 LR2 {% endif %}{% if xl or xh %}; SET LR14 LR3 {% endif %} ;;
{% endif %}
{% if (yl or yh) and y %}INC LR13 {{y}} ;;{% endif %}
{% if (xl or xh) and x %}INC LR14 {{x}} ;;{% endif %}
{% if yl %}BLT.S LR13 CR0 z_{{tag}} ;;{% endif %}
{% if yh %}BGE.S LR13 {{cr.input_bounds}}.L z_{{tag}} ;;{% endif %}
{% if xl %}BLT.S LR14 CR0 z_{{tag}} ;;{% endif %}
{% if xh %}BGE.S LR14 {{cr.input_bounds}}.H z_{{tag}} ;;{% endif %}
{% set delta = delta - (in0_d3*ib if pitch_step else 0) %}
{% if shifted == 2 %}ADD LR15 LR15 {{cr.spatial_arg}} ;;{% endif %}
{% if delta > 255 %}{{ off('LR15',delta) }}{% endif %}
    LD.MULT.CYCLIC {{'LR5' if direct else 'LR15'}} {{cr.patches if shifted else cr.in0}} {{dst}} {% if 0 < delta <= 255 %}; INC LR15 {{delta}}{% endif %}{% if yl or yh or xl or xh %}; B a_{{tag}}{% endif %} ;;
{% if yl or yh or xl or xh %}
z_{{tag}}:
    {% if gather_ra %}LD.MULT R0 LR0 {{cr.weights}}{% else %}LD.MULT.CYCLIC LR0 {{cr.weights}} {{dst}}{% endif %} ;;
a_{{tag}}:
{% endif %}
{% endmacro %}
{% macro paired_path(tag, interior) %}
{% if interior %}
    SET LR13 CR0 ; SET LR14 LR11 ;;
    INC LR13 64 ; INC LR14 64 ;;
{% endif %}
{% for start in range(0,kh*kw-1,4) %}
{% set n = [2,(kh*kw-start)//2]|min %}
{% for k in range(2*n) %}
    {{ load(order[start+k],0,tag ~ (start+k),slots[k],k%2 == 0,false,interior) }}
{% endfor %}
{% if not interior %}
    SET LR13 CR0 ; SET LR14 LR11 ;;
    INC LR13 64 ; INC LR14 64 ;;
{% endif %}
    {{ phase(n,tag ~ 'pair' ~ start,['LR13','LR14']) }}
{% endfor %}
{% if kh*kw % 2 %}
{% if kh == 3 and kw == 3 %}
{% if not interior %}
    {# The final split-coefficient tap is (2, 0). Skip its entire dot
       loop where it falls below or to the left of the input plane. #}
    {% set skip = 'packed_done' if fast and ob == 1 else 'skip_' ~ tag ~ 'single' %}
    SET LR13 LR2 ; BLT.S LR3 CR0 {{skip}} ;;
    BGE.S LR13 {{cr.input_bounds}}.L {{skip}} ; INC LR13 2 ;;
{% endif %}
    {{ load(order[kh*kw-1],0,tag ~ 'singlehi','LR0',2,false,interior) }}
    {{ load(order[kh*kw-1],0,tag ~ 'singlelo','LR10',false,false,interior) }}
{% if not interior %}
    SET LR13 CR0 ;;
    INC LR13 64 ;;
{% endif %}
    {{ phase(1,tag ~ 'single',['LR13']) }}
{% if not interior %}
    {% set end = 'packed_done' if fast else 'end_' ~ tag ~ 'single' %}
    {% if ob > 1 %}B {{end}} ;;{% endif %}
    {% if not fast or ob > 1 %}{{skip}}:{% endif %}
    {% if ob > 1 %}
    ADD LR6 LR6 LR8 ;;
    INC LR6 1 ;;
    {% if not fast %}{{end}}:{% endif %}
    {% endif %}
{% endif %}
{% else %}
    {{ load(order[kh*kw-1],0,tag ~ 'single','LR0',false,false,interior) }}
    {{ phase(1,tag ~ 'single') }}
{% endif %}
{% endif %}
{% endmacro %}
{% macro phase(n, tag, loc=slots) %}
    SET LR7 {{cr.filter_h}}.H ; LD.MULT R0 LR6 {{cr.weights}} {% if n*digits == 1 %}; DEC LR8 1 {% endif %} ;;
d_{{tag}}:
{% for k in range(n * digits) %}
    MULT.RC.VV {{loc[k//digits]}} R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR7 {{full}}
    ; LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 {% if loop.first %}; INC LR7 1 {% endif %}{% if loop.last %}; BLT.S LR7 LR8 d_{{tag}}{% endif %} ;;
{% endfor %}
{% if n*digits == 1 %}INC LR8 1 ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; INC LR10 128 ; INC LR11 128 ;;
    INC LR11 128 ; INC LR12 128 ;;
    INC LR12 128 ;;
    DEC LR1 1 ;;
    INC LR12 128 ;;
{% if pair and kh*kw > 1 %}
    SET LR7 {{cr.filter_h}}.H ; SET LR8 CR0 ; SET LR13 {{cr.spatial_arg}} ;;
    SET LR9 LR13 ;;
    INC LR8 64 ; DEC LR13 1 ; LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.in0}} LR10 ;;
    BEQ LR13 CR0 shift_end ; SET LR15 CR0 ;;
    DEC LR13 1 ; DEC LR9 1 ;;
shift_row:
    INC LR7 1 ; MULT.RC.VE LR8 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR7 ;;
    INC LR9 1 ; INC LR15 1 ; MULT.RC.VE LR8 {{cr.filter_w}} 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR9 ; BLT.S LR15 LR13 shift_row ; LD.MULT.CYCLIC LR15 {{cr.in0}} LR10 ;;
shift_end:
    INC LR7 1 ; MULT.RC.VE LR8 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR7 ;;
    INC LR9 1 ; MULT.RC.VE LR8 {{cr.filter_w}} 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR9 ;;
{% endif %}
    {{ off('LR2',-padding) }}
{% for i in range(padding) %}SUB LR4 LR4 {{cr.input_steps}}.L ;;{% endfor %}
    {{ off('LR4',-padding*ib) }}
scan:
    SET LR3 CR0 ; SET LR5 LR4 ;;
    {{ off('LR3',-padding) }}
pixel:
    SET LR6 CR1 ; SET LR9 CR0 ;;
block:
    LD.MULT R0 LR6 {{cr.weights}} ; SET LR8 {{cr.counts}}.L ;;
{% if ob > 1 %}
    SET LR7 CR0 ;;
    INC LR7 {{ob-1}} ;;
    BNE LR9 LR7 block_init ;;
    SET LR8 {{cr.counts}}.H ;;
block_init:
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR6 1 ;;
{% if pair %}
{% if fast %}
    BLT.S LR2 CR0 edge ;;
    SET LR13 {{cr.input_bounds}}.L ; SET LR14 {{cr.input_bounds}}.H ; BLT.S LR3 CR0 edge ;;
    DEC LR13 2 ; DEC LR14 2 ;;
    BGE.S LR2 LR13 edge ;;
    BGE.S LR3 LR14 edge ;;
    {{ paired_path('i',true) }}
    B packed_done ;;
edge:
{% endif %}
    {{ paired_path('e',false) }}
{% if fast %}packed_done:{% endif %}
{% elif gather %}
    SET LR10 CR1 ; SET LR11 CR1 ; SET LR13 LR2 ;;
    INC LR11 1 ; SET LR14 LR3 ; SET LR15 LR5 ;;
{% if broadcast_interior %}
    {# Check the entire footprint once, then stream each full filter row. #}
    BLT.S LR2 CR0 broadcast_edge ;;
    BLT.S LR3 CR0 broadcast_edge ;;
    BGE.S LR2 {{cr.spatial_arg}}.L broadcast_edge ;;
    BGE.S LR3 {{cr.spatial_arg}}.H broadcast_edge ;;
    SET LR7 CR0 ;;
broadcast_full_row:
    LD.MULT R0 LR15 {{cr.in0}} ;;
{% for x in range(kw) %}
    {{ broadcast_mac(next_pixel=not loop.last) }}
{% endfor %}
    ADD LR15 LR15 {{cr.input_steps}}.L ; INC LR7 1 ;;
    {% if kw > 1 %}DEC LR15 {{kw-1}} ;{% endif %} BLT.S LR7 {{cr.filter_h}}.L broadcast_full_row ;;
    B broadcast_done ;;
broadcast_edge:
{% endif %}
    SET LR8 LR3 ;;
    INC LR8 {{kw-1}} ;;
broadcast_tap:
    BLT.S LR13 CR0 broadcast_zero ;;
    BGE.S LR13 {{cr.input_bounds}}.L broadcast_zero ;;
    BLT.S LR14 CR0 broadcast_zero ;;
    BGE.S LR14 {{cr.input_bounds}}.H broadcast_zero ;;
    LD.MULT R0 LR15 {{cr.in0}} ;;
    {{ broadcast_mac(edge=true) }}
broadcast_zero:
    INC LR6 {{cin*digits}} ;;
broadcast_next:
    INC LR14 1 ; INC LR15 1 ; BLT.S LR14 LR8 broadcast_tap ;;
    SET LR14 LR3 ; INC LR13 1 ; ADD LR15 LR15 {{cr.input_steps}}.L ;;
    {{ off('LR15',-kw) }}
    SUB LR7 LR13 LR2 ;;
    BLT.S LR7 {{cr.filter_h}}.L broadcast_tap ;;
{% if broadcast_interior %}broadcast_done:{% endif %}
{% elif kh*kw <= 9 %}
{% for start in range(0,kh*kw*ib,4) %}
{% set n = [4,kh*kw*ib-start]|min %}
{% for k in range(n) %}
    {{ load((start+k)//ib,(start+k)%ib,'v' ~ (start+k),slots[k]) }}
{% endfor %}
    {{ phase(n,'v' ~ start) }}
{% endfor %}
{% else %}
    SET LR13 LR2 ; SET LR14 LR3 ; SET LR15 LR5 ;;
ky:
    BLT.S LR13 CR0 tap_zero ;;
    BGE.S LR13 {{cr.input_bounds}}.L tap_zero ;;
    BLT.S LR14 CR0 tap_zero ;;
    BGE.S LR14 {{cr.input_bounds}}.H tap_zero ;;
{% for k in range(ib) %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} {{slots[k]}} {% if not loop.last %}; INC LR15 1 {% endif %} ;;
{% endfor %}
    B tap_dot ;;
tap_zero:
{% for k in range(ib) %}
    LD.MULT.CYCLIC LR0 {{cr.weights}} {{slots[k]}} ;;
{% endfor %}
    {{ off('LR15',ib-1) }}
tap_dot:
    {{ phase(ib,'generic') }}
    INC LR14 1 ; INC LR15 1 ;;
    SUB LR7 LR14 LR3 ;;
    BLT.S LR7 {{cr.filter_w}} ky ;;
    SET LR14 LR3 ; INC LR13 1 ; ADD LR15 LR15 {{cr.input_steps}}.L ;;
    {{ off('LR15',-kw*ib) }}
    SUB LR7 LR13 LR2 ;;
    BLT.S LR7 {{cr.filter_h}}.L ky ;;
{% endif %}
{% if ob > 1 %}
    SET LR7 CR0 ;;
    INC LR7 {{ob-1}} ;;
    BGE.S LR9 LR7 last_block ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR9 1 ; INC LR1 1 ; B block ;;
last_block:
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.store_ds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR3 {{stride}} ; INC LR5 {{stride*ib}} ; BLT.S LR3 {{cr.output_bounds}}.H pixel ;;
    INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.input_steps}}.H ; BLT.S LR2 {{cr.output_bounds}}.L scan ;;
    HALT ;;
