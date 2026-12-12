{# The spatial stencil walks columns in memory and applies vertical shifts in
   the multiply. A raw vector covers 128 input-height positions. #}
{% set ih = in0_d2 %}
{% set oh = out0_d2 %}
{% set ow = out0_d3 %}
{% set ip = 128 // ih if ih in [16,32,64] else 1 %}
{% set op = [1,128 // oh]|max %}
{% set iy = (ih+127)//128 %}
{% set raw = 128//stride %}
{% set ci = cin//groups %}
{% set block = 1 + ((ci+15)//16)*3*kw %}
{% set packed = stride == 1 and ip > 1 and ih == oh and ow == in0_d3 and ow % ip == 0 and kh == 3 and kw == 3 and padding == 1 %}
{% set nc = (oh+raw-1)//raw %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.tails ~ '.H' if packed else cr.sizes ~ '.L' %}
{% set mask = cr.sizes ~ '.H' %}
{% macro shift(r,v) %}
    {% for i in range((v|abs)//255) %}{{ 'INC' if v>0 else 'DEC' }} {{r}} 255 ;;{% endfor %}
    {% if (v|abs)%255 %}{{ 'INC' if v>0 else 'DEC' }} {{r}} {{(v|abs)%255}} ;;{% endif %}
{% endmacro %}
{% macro imm(r,v) %}
    SET {{r}} CR0 ;;
    {% for i in range(v.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (v//(2**i))%2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro scale(r,v) %}
    SET LR15 {{r}} ; SET {{r}} CR0 ;;
    {% for i in range(v.bit_length()) %}
    {% if (v//(2**i))%2 %}ADD {{r}} {{r}} LR15 ;;{% endif %}
    {% if not loop.last %}ADD LR15 LR15 LR15 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro packed_coefficients() %}
    SET LR12 LR8 ; LD.MULT R0 LR9 {{cr.weights}} ;;
    INC.MODP2 LR12 CR0 4 ;;
    ADD LR15 LR12 LR12 ;;
    ADD LR12 LR12 LR15 ; SET LR15 CR1 ;;
    {% for j in range(3) %}
    MULT.RC.VE LR11 LR12 0 LR15 {{mask}} {{q}} ; ACC.ADD ;;
    MULT.RC.VE LR11 LR12 0 LR0 {{mask}} {{q}} ; ACC.ADD ; INC LR11 1 ; INC LR12 1 ;;
    MULT.RC.VE LR11 LR12 0 LR6 {{mask}} {{q}} ; ACC.ADD ; INC LR11 1 ; INC LR12 1 ; INC LR9 1{% if not loop.last %} ; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
    {% if not loop.last %}DEC LR11 2 ; DEC LR12 2 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro tap(x) %}
    {% if packed %}
    SET LR11 CR0 ;;
    INC LR11 {{127+(x-1)*ih}} ;;
    {{packed_coefficients()}}
    {% else %}
    SET LR10 LR4 ;;
    {% if stride == 2 %}ADD LR10 LR10 LR10 ;;{% endif %}
    {{shift('LR10',x-padding)}}
    {% if padding %}BLT.S LR10 CR0 skip_x{{x}} ;; BGE.S LR10 {{cr.bounds}}.L skip_x{{x}} ;;{% endif %}
    {% if ip > 1 %}
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ip}} ;;
div_x{{x}}:
    BLT.S LR10 LR12 rem_x{{x}} ;;
    SUB LR10 LR10 LR12 ; INC LR11 1 ; B div_x{{x}} ;;
rem_x{{x}}:
    ADD LR12 LR7 LR11 ;;
    {% for i in range(ih.bit_length()-1) %}ADD LR10 LR10 LR10 ;;{% endfor %}
    SET LR11 LR10 ; SET LR13 CR0 ; LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ;;
    {% else %}
    {% if iy > 1 %}{{scale('LR10',iy)}}{% endif %}
    ADD LR12 LR7 LR10 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    ADD LR12 LR12 LR5 ; INC LR11 128 ;;
    LD.MULT.CYCLIC LR12 {{cr.in0}} LR11 ;;
    {% if padding %}
    BEQ LR5 CR0 no_prev{{x}} ;;
    DEC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ;;
    INC LR12 1 ;;
no_prev{{x}}:
    {% endif %}
    {% if iy > 1 and kh > padding+1 %}
    SET LR13 LR11 ;;
    INC LR13 128 ; INC LR12 1 ; BGE.S LR5 {{cr.bounds}}.H no_next{{x}} ;;
    LD.MULT.CYCLIC LR12 {{cr.in0}} LR13 ; B loaded_next{{x}} ;;
no_next{{x}}:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR13 ;;
loaded_next{{x}}:
    {% elif kh > padding+1 %}
    INC LR13 255 ;; INC LR13 1 ; LD.MULT.CYCLIC LR0 {{cr.weights}} LR13 ;;
    {% endif %}
    {% endif %}
    {{shift('LR11',-padding)}}
    {% if ci>1 %}
    SET LR12 LR8 ;;
    INC.MODP2 LR12 CR0 4 ;;
    {{scale('LR12',kh)}}
    {% else %}SET LR12 CR0 ;;
    {% endif %}
    {% for j in range(3) %}
    {% if j %}{{shift('LR11',1-kh)}} {{shift('LR12',1-kh)}}{% endif %}
    LD.MULT R0 LR9 {{cr.weights}} ;;
    INC LR9 1 ;;
    {% for y in range(kh) %}
    {% set d = y-padding %}
    MULT.RC.VE LR11 LR12 {{y+1}} LR0 {{mask}} {{q}} ; ACC.ADD{% if y %} ; INC LR11 1 ; INC LR12 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% if padding and not packed %}B done_x{{x}} ;;
skip_x{{x}}:
    INC LR9 3 ;;
done_x{{x}}:
    {% endif %}
    {% endif %}
{% endmacro %}
{% macro activate() %}
    SET LR10 CR1 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR0 ;;
    SET LR15 CR0 ;;
    SET LR13 CR0 ;; INC LR13 62 ;;
sample_loop:
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR15 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR15 ; BLT.S LR15 LR13 sample_loop ;;
    SET LR15 CR0 ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR15 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR15 1 ; LD.MULT.CYCLIC LR15 {{cr.samples}} LR0 ;;
sample_sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR15 1 ; LD.MULT.CYCLIC LR15 {{cr.samples}} LR0 ; BLT.S LR15 LR13 sample_sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    SET LR3 CR0 ; DEC LR1 1 ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    INC LR2 4 ;;
    {{imm('LR14',cout//groups)}}
channel:
    SET LR4 CR0 ;;
    {% if packed %}SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
packed_row:
    {% else %}
column_group:
    SET LR5 CR0 ;;
height_group:
    SET LR6 CR0 ;;
tile:
    SET LR15 CR0 ;;
    BNE LR5 CR0 not_first ;;
    INC LR15 2 ;;
not_first:
    BLT.S LR5 {{cr.bounds}}.H mask_ready ;;
    INC LR15 1 ;;
mask_ready:
    LD.MASK LR15 {{cr.masks}} ;;
    {% endif %}
    SET LR7 LR3 ; SET LR9 LR2 ; SET LR8 CR0 ;;
    LD.MULT R0 LR9 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR9 1 ;;
input_channel:
    {% if packed %}
    ADD LR10 LR7 LR5 ; SET LR11 CR0 ;;
    INC LR11 128 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR11 ;;
    BEQ LR4 CR0 left_zero ;;
    DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    INC LR10 1 ; B left_ready ;;
left_zero:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ;;
left_ready:
    INC LR10 1 ; INC LR11 128 ; SET LR13 LR4 ;;
    INC LR13 {{ip}} ;;
    BGE.S LR13 {{cr.geometry}}.H right_zero ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR11 ; B right_ready ;;
right_zero:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR11 ;;
right_ready:
    {% endif %}
    {% for x in range(kw) %}{{tap(x)}}{% endfor %}
    {% if ci > 1 %}
    ADD LR7 LR7 {{cr.plane}} ; INC LR8 1 ;;
    SET LR15 LR8 ;;
    INC.MODP2 LR15 CR0 4 ;;
    BEQ LR15 CR0 next_ci ;;
    DEC LR9 {{3*kw}} ;;
next_ci:
    {{imm('LR15',ci)}}
    BLT.S LR8 LR15 input_channel ;;
    {% endif %}
    {{activate()}}
    {% if packed %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR5 1 ; INC LR4 {{ip}} ;;
    BLT.S LR4 {{cr.geometry}}.H packed_row ;;
    {% elif stride == 1 and op == 1 %}
    SET LR15 {{cr.geometry}}.L ; DEC LR15 1 ;;
    BGE.S LR5 LR15 direct_tail ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; B written ;;
direct_tail:
    ACTIVATE.QUANTIZE identity {{cr.tails}}.L {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
written:
    INC LR5 1 ;;
    BLT.S LR5 {{cr.geometry}}.L height_group ;;
    INC LR4 1 ;;
    {% else %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tiles}} LR6 ;;
    INC LR6 1 ;;
    {% if op>1 %}
    INC LR4 1 ;;
    BGE.S LR4 {{cr.geometry}}.H gather ;;
    {{imm('LR15',op)}}
    BLT.S LR6 LR15 tile ;;
    {% else %}
    INC LR5 1 ;;
    BGE.S LR5 {{cr.geometry}}.L gather ;;
    SET LR15 CR1 ;;
    INC LR15 {{stride-1}} ;;
    BLT.S LR6 LR15 tile ;;
    {% endif %}
gather:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; MULT.EE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
gather_tile:
    SET LR10 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR7 {{cr.tiles}} ;;
    INC LR12 {{oh if op>1 else raw}} ;;
    {% if op == 1 %}
    BNE LR5 {{cr.geometry}}.L gather_lane ;;
    SET LR13 LR7 ;;
    INC LR13 1 ;;
    BNE LR13 LR6 gather_lane ;;
    SET LR12 CR0 ;; INC LR12 {{(oh-1)%raw+1}} ;;
    {% endif %}
gather_lane:
    MULT.EE LR10 CR1 0 LR0 {{mask}} {{oq}} ; AGG.SUM LR9 {{mask}} ; INC LR9 1 ;;
    INC LR10 {{stride}} ; DEC LR12 1 ; BNE LR12 CR1 gather_lane ;;
    INC LR7 1 ;;
    BLT.S LR7 LR6 gather_tile ;;
gather_store:
    {% if op>1 %}BGE.S LR4 {{cr.geometry}}.H tail ;;{% else %}BGE.S LR5 {{cr.geometry}}.L tail ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.tails}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; B stored ;;
tail:
    ACTIVATE.QUANTIZE identity {{cr.tails}}.L {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
stored:
    {% if op == 1 %}BLT.S LR5 {{cr.geometry}}.L height_group ;; INC LR4 1 ;;{% endif %}
    {% endif %}
    {% if not packed %}BLT.S LR4 {{cr.geometry}}.H column_group ;;{% endif %}
    {{imm('LR15',block)}}
    ADD LR2 LR2 LR15 ; DEC LR14 1 ;;
    BNE LR14 CR0 same_group ;;
    {{imm('LR14',cout//groups)}}
    {{imm('LR15',ci)}}
group_input:
    ADD LR3 LR3 {{cr.plane}} ; DEC LR15 1 ; BNE LR15 CR1 group_input ;;
same_group:
    {{imm('LR15',5+cout*block)}}
    BLT.S LR2 LR15 channel ;;
    HALT ;;
