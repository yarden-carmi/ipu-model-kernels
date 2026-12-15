{% if in0_d1 <= 64 and in0_d3 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
fast_batch:
    SET LR3 LR2 ; SET LR9 CR0 ;;
fast_height:
    SET LR11 CR0 ; SET LR8 CR0 ;;
fast_channel:
    SET LR5 LR3 ; SET LR12 CR0 ;;
{% if in0_d1 < 64 %}
    SET LR6 CR0 ;;
    INC LR6 {{in0_d1}} ;;
    BGE.S LR8 LR6 fast_zeros ;;
{% endif %}
fast_chunk:
    SUB LR5 LR5 {{cr.step}} ; SET LR7 CR0 ; SET LR6 CR0 ;;
    INC LR6 125 ; DEC LR7 1 ;;
    LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.step}} ;;
fast_pixel:
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.step}} ; INC LR7 1 ; BLT.S LR7 LR6 fast_pixel ;;
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    ADD LR5 LR5 {{cr.step}} ; INC LR12 1 ;;
{% if in0_d3 // 128 > 1 %}
    SET LR6 CR0 ;;
{% for i in range(0, in0_d3 // 128, 255) %}
    INC LR6 {{[255, in0_d3 // 128 - i]|min}} ;;
{% endfor %}
    BLT.S LR12 LR6 fast_chunk ;;
{% endif %}
    B fast_next ;;
{% if in0_d1 < 64 %}
fast_zeros:
{% if in0_d3 // 128 <= 32 %}
{% for i in range(in0_d3 // 128) %}
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endfor %}
{% else %}
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR12 1 ;;
    SET LR6 CR0 ;;
{% for i in range(0, in0_d3 // 128, 255) %}
    INC LR6 {{[255, in0_d3 // 128 - i]|min}} ;;
{% endfor %}
    BLT.S LR12 LR6 fast_zeros ;;
{% endif %}
{% endif %}
fast_next:
    INC LR11 1 ; INC LR8 1 ;;
    BLT.S LR8 LR14 fast_channel ;;
    ADD LR3 LR3 {{cr.heightstep}} ; INC LR9 1 ; BLT.S LR9 {{cr.height}} fast_height ;;
    ADD LR2 LR2 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batchlimit}} fast_batch ;;
    HALT ;;
{% else %}
{# Walk each group of 64 channels in the output's packed order. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR9 CR0 ;;
height:
    SET LR4 LR3 ; SET LR11 CR0 ; SET LR8 CR0 ;;
group:
    SET LR12 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
    DEC LR7 1 ;;
channel:
    SUB LR5 LR4 {{cr.step}} ; SET LR6 CR0 ;;
pixel:
    LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.step}} ;;
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; INC LR6 1 ;;
    BNE LR7 LR15 no_store ;;
{% if in0_d1 % 64 %}
    BNE LR8 {{cr.groups}} store_full ;;
    SET LR7 CR0 ;;
{% for i in range(0, ((in0_d1 % 64) * in0_d3) // 128, 255) %}
    INC LR7 {{ [255, ((in0_d1 % 64) * in0_d3) // 128 - i] | min }} ;;
{% endfor %}
    BLT.S LR13 LR7 store_full ;;
{% if ((in0_d1 % 64) * in0_d3) % 128 %}
    BNE LR13 LR7 store_zero ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR13 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ; B no_store ;;
{% endif %}
store_zero:
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR13 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ; B no_store ;;
store_full:
{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR13 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
no_store:
    BLT.S LR6 {{cr.width}} pixel ;;
    INC.MODP2 LR11 CR1 7 ; INC LR12 1 ;;
    BLT.S LR12 LR14 channel ;;
{% if in0_d3 % 2 %}
{% if in0_d1 % 64 %}
    BNE LR8 {{cr.groups}} odd_full ;;
    SET LR7 CR0 ;;
{% for i in range(0, ((in0_d1 % 64) * in0_d3) // 128, 255) %}
    INC LR7 {{ [255, ((in0_d1 % 64) * in0_d3) // 128 - i] | min }} ;;
{% endfor %}
    BLT.S LR13 LR7 odd_full ;;
{% if ((in0_d1 % 64) * in0_d3) % 128 %}
    BNE LR13 LR7 odd_zero ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; B odd_done ;;
{% endif %}
odd_zero:
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; B odd_done ;;
odd_full:
{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% if in0_d1 % 64 %}
odd_done:
{% endif %}
{% endif %}
    BNE LR11 CR0 no_carry ;;
    INC LR4 1 ;;
no_carry:
    INC LR8 1 ; BLT.S LR8 {{cr.groups}} group ;;
    ADD LR3 LR3 {{cr.heightstep}} ; INC LR9 1 ; BLT.S LR9 {{cr.height}} height ;;
    ADD LR2 LR2 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batchlimit}} batch ;;
    HALT ;;
{% endif %}
