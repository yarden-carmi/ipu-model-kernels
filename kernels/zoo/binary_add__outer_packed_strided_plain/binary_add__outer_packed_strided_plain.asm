{% set pack = 128 // in0_d0 %}
{% set pitch = (in0_d1 + pack - 1) // pack %}
{% set aligned = in0_d1 % pack == 0 and (out0_d0 * out0_d1 // in0_d2 + 1) * in0_d0 + 1 < pack * in0_d0 %}
{% macro emit(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR2 LR0 ;;
{% endmacro %}
{% macro second() %}
    MULT.EE LR8 CR1 0 LR15 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; INC LR8 1 ; ADD LR4 LR4 {{ cr.steps }}.L ; ADD LR5 LR5 {{ cr.steps }}.L
{% endmacro %}
// k = a + A*b + A*B*c is a canonical storage index before packing.
// LR13 tracks (k % D)*pitch; LR4 tracks b'*A+a'; LR5 is its packed lane.
    DEC LR0 1 ; DEC LR1 1 ; DEC LR2 1 ;;
    INC LR12 127 ;;
batch:
    SET LR11 LR14 ; SET LR7 {{ cr.dims }}.H ;;
spatial:
    SET LR13 LR11 ; SET LR4 CR0 ; SET LR10 {{ cr.dims }}.L ;;
origin_div:
    BLT.S LR13 {{ cr.dims }}.L origin_row ;;
    SUB LR13 LR13 {{ cr.dims }}.L ; ADD LR4 LR4 {{ cr.steps }}.H ; B origin_div ;;
origin_row:
    SET LR5 LR4 ; SET LR6 LR13 ;;
{% for bit in range(pitch.bit_length() - 2, -1, -1) %}
    ADD LR6 LR6 LR6 ;;
{% if (pitch // (2 ** bit)) % 2 %}
    ADD LR6 LR6 LR13 ;;
{% endif %}
{% endfor %}
    SET LR13 LR6 ;;
origin_bank:
    BLT.S LR5 {{ cr.wrap }}.H chunk ;;
    SUB LR5 LR5 {{ cr.wrap }}.H ; INC LR6 1 ; B origin_bank ;;
chunk:
    LD.MULT R1 LR3 {{ cr.in1 }} ; SET LR8 LR12 ; ADD LR9 LR12 LR10 ; BGE.S LR12 LR10 short ;;
    ADD LR9 LR12 LR12 ; DEC LR10 128 ; B prime ;;
short:
    DEC LR9 1 ; SET LR10 CR0 ; B prime ;;
prime:
    INC LR9 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
gather:
    MULT.EE LR5 CR1 0 LR15 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 ; ADD LR13 LR13 {{ cr.row_steps }}.L ; ADD LR6 LR6 {{ cr.row_steps }}.L ; BGE.S LR13 {{ cr.wrap }}.L carry ;;
{% if in0_d1 <= pack or in0_d1 % pack == 0 %}
    {{ second() }} ; BGE.S LR5 {{ cr.span }}.H normalize ;;
{% else %}
    {{ second() }} ; B normalize ;;
{% endif %}
next:
    BGE.S LR8 LR9 chunk_end ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; BNE LR2 LR12 gather ;;
    {{ emit('CR15.L') }}
    B gather ;;
carry:
    {{ second() }} ;;
    SUB LR13 LR13 {{ cr.row_steps }}.H ; SUB LR6 LR6 {{ cr.row_steps }}.H ; ADD LR4 LR4 {{ cr.steps }}.H ;;
    ADD LR5 LR5 {{ cr.steps }}.H ;;
{% if aligned %}
    BLT.S LR5 {{ cr.wrap }}.H next ;;
normalize:
    BLT.S {{ cr.span }}.L LR4 plane_wrap ;;
    SUB LR5 LR5 {{ cr.wrap }}.H ; INC LR6 1 ; B next ;;
plane_wrap:
    SUB LR4 LR4 {{ cr.span }}.L ; SUB LR5 LR5 {{ cr.wrap }}.H {% if pitch > 1 %}; DEC LR6 {{ pitch - 1 }}{% endif %} ;;
    INC LR5 1 ; B next ;;
{% else %}
normalize:
    BGE.S {{ cr.span }}.L LR4 bank_down ;;
    SUB LR4 LR4 {{ cr.span }}.L ; SUB LR5 LR5 {{ cr.span }}.L ;;
bank_down:
    BGE.S LR5 CR0 bank_up ;;
    ADD LR5 LR5 {{ cr.wrap }}.H ; DEC LR6 1 ; B bank_down ;;
bank_up:
    BLT.S LR5 {{ cr.wrap }}.H next ;;
    SUB LR5 LR5 {{ cr.wrap }}.H ; INC LR6 1 ; B bank_up ;;
{% endif %}
chunk_end:
    INC LR3 1 ; BNE LR2 LR12 chunk_done ;;
    {{ emit('CR15.L') }}
chunk_done:
    BNE LR10 CR0 chunk ;;
    DEC LR7 1 ; ADD LR11 LR11 {{ cr.steps }}.H ;;
    BNE LR7 CR0 spatial ;;
{% if (out0_d1 * out0_d2) % 128 %}
    {{ emit(cr.tail ~ '.L') }}
{% endif %}
{% if 2 * out0_d2 > (out0_d1 * out0_d2 + 127) // 128 %}
    ADD LR15 LR1 {{ cr.tail }}.H ;;
padding:
    {{ emit(cr.scalar ~ '.H') }}
    BLT.S LR1 LR15 padding ;;
{% endif %}
    SET LR15 CR0 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.steps }}.H batch ;;
    HALT ;;
