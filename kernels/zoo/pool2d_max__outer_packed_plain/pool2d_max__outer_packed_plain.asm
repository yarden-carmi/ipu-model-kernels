{% if k == 2 and stride == 2 and padding == 0 and in0_d0 == 1 and out0_d3 <= 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR1 ;;
    SET LR6 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{out0_d3}} ;;
fast_plane:
    SET LR2 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
fast_row:
    SET LR4 LR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
fast_pixel:
    SET LR7 LR4 ; SET LR10 LR3 ;;
    INC LR7 {{(in0_d3 + 31) // 32}} ; INC LR10 1 ;;
    LD.MULT R0 LR4 {{cr.in0}} ;;
    MULT.EE LR3 CR1 0 LR6 {{cr.mask}}.L {{cr.qf_in0}}.L ; AGG.MAX.FIRST LR5 {{cr.mask}}.H ; INC LR5 1 ;;
    MULT.EE LR10 CR1 0 LR6 {{cr.mask}}.L {{cr.qf_in0}}.L ; AGG.MAX LR5 {{cr.mask}}.H ; LD.MULT R0 LR7 {{cr.in0}} ;;
    MULT.EE LR3 CR1 0 LR6 {{cr.mask}}.L {{cr.qf_in0}}.L ; AGG.MAX LR5 {{cr.mask}}.H ;;
    MULT.EE LR10 CR1 0 LR6 {{cr.mask}}.L {{cr.qf_in0}}.L ; AGG.MAX LR5 {{cr.mask}}.H ; INC LR3 2 ; INC LR9 1 ;;
    BLT.S LR9 LR11 fast_more ;;
    B fast_row_done ;;
fast_more:
    BLT.S LR3 {{cr.xstep}} fast_pixel ;;
    SET LR3 CR0 ; INC LR4 1 ; B fast_pixel ;;
fast_row_done:
    INC LR2 1 ;;
    BLT.S LR2 {{cr.rows}} fast_not_last ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.packed_tail}}.{% if out0_d2 % 2 %}H{% else %}L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; B fast_plane_done ;;
fast_not_last:
    SET LR10 LR2 ;;
    INC.MODP2 LR10 CR0 1 ;;
    BNZ LR10 fast_next_row ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.packed_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; SET LR5 CR0 ;;
    DEC LR5 1 ; INC LR1 1 ;;
fast_next_row:
    INC LR0 {{2 * ((in0_d3 + 31) // 32)}} ; B fast_row ;;
fast_plane_done:
    INC LR0 {{(in0_d2 - 2 * (out0_d2 - 1)) * ((in0_d3 + 31) // 32)}} ; INC LR8 1 ; INC LR1 1 ; BLT.S LR8 {{cr.planes}} fast_plane ;;
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR15 CR1 ;;
plane:
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
{% if padding %}    DEC LR0 {{padding}} ; DEC LR1 {{padding * ((in0_d3 + 31) // 32)}} ;;
{% endif %}
row:
    SET LR4 CR0 ;;
{% if padding %}    DEC LR4 {{padding}} ;;
{% endif %}
pixel:
    SET LR8 LR0 ; SET LR11 LR1 ; SET LR9 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 {{k - 1}} ;;
ytap:
    BLT.S LR8 CR0 ynext ;;
    BGE.S LR8 {{cr.height}} ynext ;;
    SET LR6 LR4 ;;
{% for tap in range(k) %}
    BLT.S LR6 CR0 xnext_{{tap}} ;;
    BGE.S LR6 {{cr.width}} xnext_{{tap}} ;;
    SET LR12 LR6 ; SET LR7 LR11 ;;
{% for chunk in range((in0_d3 - 1) // 32) %}
    BLT.S LR12 {{cr.xstep}} xready_{{tap}} ;;
    DEC LR12 32 ; INC LR7 1 ;;
{% endfor %}
xready_{{tap}}:
    LD.MULT R0 LR7 {{cr.in0}} ; SET LR13 CR0 ; BNZ LR9 more_{{tap}} ;;
    MULT.EE LR12 CR1 0 LR13 {{cr.mask}}.L {{cr.qf_in0}}.L ; AGG.MAX.FIRST LR5 {{cr.mask}}.H ; SET LR9 CR1 ; B xnext_{{tap}} ;;
more_{{tap}}:
    MULT.EE LR12 CR1 0 LR13 {{cr.mask}}.L {{cr.qf_in0}}.L ; AGG.MAX LR5 {{cr.mask}}.H ;;
xnext_{{tap}}:
    INC LR6 1 ;;
{% endfor %}
ynext:
    INC LR8 1 ; INC LR11 {{(in0_d3 + 31) // 32}} ; DEC LR14 1 ; BNZ LR14 ytap ;;
    BEQ LR4 {{cr.xend}} rowtail ; INC.MODP2 LR5 CR1 7 ;;
    BNZ LR5 advance ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.mask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
advance:
    INC LR4 {{stride}} ; B pixel ;;
rowtail:
{% if out0_d3 <= 64 %}
    INC LR3 1 ; BLT.S LR3 {{cr.rows}} packed_continue ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.packed_tail}}.{% if out0_d2 % 2 %}H{% else %}L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; B plane_done ;;
packed_continue:
    SET LR6 LR3 ;;
    INC.MODP2 LR6 CR0 1 ; BNZ LR6 packed_next ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.packed_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; SET LR5 CR0 ;;
packed_next:
    INC LR0 {{stride}} ; INC LR1 {{stride * ((in0_d3 + 31) // 32)}} ; B row ;;
plane_done:
{% else %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR3 1 ; SET LR5 CR0 ;;
    INC LR0 {{stride}} ; INC LR1 {{stride * ((in0_d3 + 31) // 32)}} ; BLT.S LR3 {{cr.rows}} row ;;
{% endif %}
    INC LR15 1 ; ADD LR1 LR1 {{cr.plane}} ; BLT.S LR15 {{cr.planes}} plane ;;
    HALT ;;
{% endif %}
