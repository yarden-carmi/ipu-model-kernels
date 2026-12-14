{# binary_mul_col: out[b,c,s,t] = in0[b,c,s,t] * in1[b,c,s] (col broadcast).
   in0 stated layout rows=[0,1,2] lanes=3 (its 'other' view: flat chunk within b
   is s*(C*Hc)+c*Hc+hr for logical (c,s,hr), sequential in (b,c,s,hr) order).
   out0 handed rows=[0,2,1]: row = b*(S*Hc*C) + s*(Hc*C) + hr*C + c.
   in1 lanes=2 rows=[0,1,3]: row(b,c,chunk), lane=s; scalar=lane s in R0 per (b,c).
   Loop: b -> c -> s -> hr(unrolled <=32). One word per row:
   MULT reads R_CYCLIC at cycle start and src LR1 after the word's INC LR1
   (hr==0 word pre-increments the lane); LR3 lags by C (INC LR3 C per row). #}
{% set Hc = (in0_d3 + 127) // 128 %}
{% set Ic = (in1_d2 + 127) // 128 %}
{% set C = in0_d1 %}
{% set dsrow = cr.ds_pair ~ '.L' %}
{% set dsfull = cr.ds_pair ~ '.H' %}
{% set srcidx = 'LR8' if in1_d2 == 1 else 'LR1' %}
{% set slimh = cr.lim1 ~ '.H' if Hc > 1 else cr.slim1 %}
{% macro row_word(hr) %}
{% set last = hr == Hc - 1 %}
{% set dsr = dsrow if last else dsfull %}
{% set din = C * Hc - (Hc - 1) if last else 1 %}
    MULT.RC.VE LR8 {{ srcidx }} 0 LR8 {{ dsr }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ dsr }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 {{ C }} ; INC LR0 {{ din }}{% if hr == 0 %} ; INC LR1 1{% endif %} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR8{% if last and in0_d2 > 1 %} ; BLT.S LR1 {{ slimh }} sloop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR7 CR0 ; DEC LR3 {{ C }} ;;
    SET LR1 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR8 ;;
    DEC LR1 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
sloop:
{% for hr in range(Hc) %}
    {{row_word(hr)}}
{% endfor %}
cnext:
{% if C * in0_d2 * Hc - 1 <= 255 %}
    SUB LR0 LR0 {{ cr.cwrap_in }} ; DEC LR3 {{ C * in0_d2 * Hc - 1 }} ; SET LR1 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR8 ;;
    DEC LR1 1 ; INC LR2 {{ Ic }} ; INC LR7 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ; BLT.S LR7 {{ cr.lim1 }}.L sloop ;;
{% else %}
    SUB LR0 LR0 {{ cr.cwrap_in }} ; SUB LR3 LR3 {{ cr.c_wrap_abs }} ; SET LR1 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR8 ;;
    DEC LR1 1 ; SUB LR3 LR3 {{ cr.lim2 }}.H ; INC LR2 {{ Ic }} ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    INC LR7 1 ; BLT.S LR7 {{ cr.lim1 }}.L sloop ;;
{% endif %}
bnext:
    ADD LR0 LR0 {{ cr.bsp_in }} ; INC LR3 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR8 ;;
    ADD LR3 LR3 {{ cr.c_wrap_abs }} ; INC LR4 1 ; BLT.S LR4 {{ cr.lim2 }}.L sloop ;;
    HALT ;;
